{ config, lib, ... }:
let
  inherit (lib)
    mapAttrs
    mapAttrs'
    mapAttrsToList
    mkEnableOption
    mkIf
    mkOption
    nameValuePair
    types
    ;
  cfg = lib.filterAttrs (_: pool: pool.enable) config.custom.disks.pools;
  minDevices = {
    single = 1;
    mirror = 2;
    raidz = 3;
    raidz2 = 4;
  };
  key = name: "zfs/${name}_key";
in
{
  options.custom.disks.pools = mkOption {
    default = { };
    description = "Encrypted zfs data pools, keyed by name. Each is mounted at /<name> and unlocked with its own zfs/<name>_key secret.";
    type = types.attrsOf (
      types.submodule {
        options = {
          enable = mkEnableOption "this zfs pool";
          mode = mkOption {
            type = types.enum (lib.attrNames minDevices);
            default = "mirror";
            description = "ZFS vdev layout for the pool.";
          };
          devices = mkOption {
            type = with types; listOf str;
            description = "The list of disk devices to use.";
          };
        };
      }
    );
  };

  config = mkIf (cfg != { }) {
    assertions = mapAttrsToList (
      name: pool:
      let
        count = builtins.length pool.devices;
      in
      {
        assertion = if pool.mode == "single" then count == 1 else count >= minDevices.${pool.mode};
        message = "Pool '${name}' has the wrong number of disks for mode '${pool.mode}'.";
      }
    ) cfg;

    sops.secrets = mapAttrs' (
      name: _:
      nameValuePair (key name) {
        sopsFile = config.custom.base.secrets.system;
        # with systemd activation, regular secrets arrive after local-fs.target, too late for the import
        neededForUsers = true;
      }
    ) cfg;

    boot.zfs.extraPools = lib.attrNames cfg;
    systemd.services = mapAttrs' (
      name: _:
      nameValuePair "zfs-import-${name}" {
        wants = [ "sops-install-secrets-for-users.service" ];
        after = [ "sops-install-secrets-for-users.service" ];
      }
    ) cfg;

    # creation-only properties reported as read-only by zfs, so disko-zfs cannot reconcile them
    disko.zfs.settings.ignoredProperties = [
      "encryption"
      "keyformat"
    ];

    services.helper-tools.backup.settings.retain.datasets = lib.concatMap (
      name:
      map (d: "${name}/${d}") (
        lib.remove "__root" (lib.attrNames config.disko.devices.zpool.${name}.datasets)
      )
    ) (lib.attrNames cfg);

    disko.devices = {
      # merged as modules, so a disk listed in two pools is a conflict
      disk = lib.mkMerge (
        mapAttrsToList (
          name: pool:
          lib.genAttrs pool.devices (device: {
            type = "disk";
            inherit device;
            content = {
              type = "gpt";
              partitions.zfs = {
                size = "100%";
                content = {
                  type = "zfs";
                  pool = name;
                };
              };
            };
          })
        ) cfg
      );

      zpool = mapAttrs (name: pool: {
        type = "zpool";
        mode = if pool.mode == "single" then "" else pool.mode;
        options = {
          ashift = "12";
          autoexpand = "on";
        };
        rootFsOptions = {
          compression = "lz4";
          # everything on these pools is large, write-once data
          recordsize = "1M";
          xattr = "sa";
          dnodesize = "auto";
          acltype = "posix";
          # children inherit /<pool>/<name> while the pool root stays unmounted
          mountpoint = "/${name}";
          canmount = "off";
          encryption = "on";
          keyformat = "hex";
          keylocation = "file://${config.sops.secrets.${key name}.path}";
        };
      }) cfg;
    };
  };
}
