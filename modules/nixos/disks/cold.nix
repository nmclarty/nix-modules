{ config, lib, ... }:
let
  inherit (lib)
    mkEnableOption
    mkIf
    mkOption
    types
    ;
  cfg = config.custom.disks.cold;
  minDevices = {
    mirror = 2;
    raidz = 3;
    raidz2 = 4;
  };
in
{
  options.custom.disks.cold = {
    enable = mkEnableOption "If cold zfs pool config should be enabled.";
    mode = mkOption {
      type = types.enum [
        "mirror"
        "raidz"
        "raidz2"
      ];
      default = "mirror";
      description = "ZFS vdev layout for the cold pool.";
    };
    devices = mkOption {
      type = with types; listOf str;
      description = "The list of disk devices to use.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = builtins.length cfg.devices >= minDevices.${cfg.mode};
        message = "Cold pool mode '${cfg.mode}' requires at least ${
          toString minDevices.${cfg.mode}
        } disks.";
      }
    ];
    sops.secrets."zfs/cold_key" = {
      sopsFile = config.custom.base.secrets.system;
      # with systemd activation, regular secrets arrive after local-fs.target, too late for the import
      neededForUsers = true;
    };
    boot.zfs.extraPools = [ "cold" ];
    systemd.services.zfs-import-cold = {
      wants = [ "sops-install-secrets-for-users.service" ];
      after = [ "sops-install-secrets-for-users.service" ];
    };
    # creation-only properties reported as read-only by zfs, so disko-zfs cannot reconcile them
    disko.zfs.settings.ignoredProperties = [
      "encryption"
      "keyformat"
    ];
    services.helper-tools.backup.settings.retain.datasets = map (d: "cold/${d}") (
      lib.remove "__root" (lib.attrNames config.disko.devices.zpool.cold.datasets)
    );
    disko.devices = {
      disk = builtins.listToAttrs (
        map (disk: {
          name = disk;
          value = {
            type = "disk";
            device = disk;
            content = {
              type = "gpt";
              partitions.zfs = {
                size = "100%";
                content = {
                  type = "zfs";
                  pool = "cold";
                };
              };
            };
          };
        }) cfg.devices
      );

      zpool.cold = {
        type = "zpool";
        inherit (cfg) mode;
        options = {
          ashift = "12";
          autoexpand = "on";
        };
        rootFsOptions = {
          compression = "lz4";
          # everything on this pool is large, write-once data
          recordsize = "1M";
          xattr = "sa";
          dnodesize = "auto";
          acltype = "posix";
          # children inherit /cold/<name> while the pool root stays unmounted
          mountpoint = "/cold";
          canmount = "off";
          encryption = "on";
          keyformat = "hex";
          keylocation = "file://${config.sops.secrets."zfs/cold_key".path}";
        };
      };
    };
  };
}
