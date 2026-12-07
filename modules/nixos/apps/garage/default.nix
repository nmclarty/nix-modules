{
  lib,
  customLib,
  config,
  ...
}:
let
  inherit (customLib.apps) mkOptions mkUser;
  cfg = config.custom.apps.garage;
  id = toString cfg.user.id;
in
{
  imports = [ ./config.nix ];
  options.custom.apps.garage = mkOptions {
    id = 2001;
    name = "garage";
    tags.default = "v2.4.1";
  };

  config = lib.mkIf cfg.enable {
    users = mkUser { inherit (cfg.user) name id; };

    systemd.tmpfiles.rules = [
      "d /srv/garage/meta 0750 ${id} ${id}"
      "d /cold/garage/data 0750 ${id} ${id}"
    ];

    disko.devices.zpool = {
      zroot.datasets."srv/garage".type = "zfs_fs";
      cold.datasets.garage = lib.mkIf config.custom.disks.cold.enable {
        type = "zfs_fs";
      };
    };

    custom.server = {
      backup.datasets = lib.optional cfg.backup "srv/garage";
      alloy.scrapes.garage.address = "127.0.0.1:3903";
      dashboards.garage = {
        url = "https://git.deuxfleurs.fr/Deuxfleurs/garage/raw/tag/v2.4.1/script/telemetry/grafana-garage-dashboard-prometheus.json";
        hash = "sha256-VUAheA6DTB8TWUhYOwH/O03XqmD7WAhEx5kF4R/Recs=";
        replacements."\${DS_DS_PROMETHEUS}" = "prometheus";
      };
    };

    virtualisation.quadlet.containers.garage = {
      unitConfig.AssertPathIsMountPoint = "/cold/garage";
      containerConfig = {
        image = "docker.io/dxflrs/garage:${cfg.tags.default}";
        user = "${id}:${id}";
        networks = [ "host" ];
        environments = {
          GARAGE_RPC_SECRET_FILE = "/run/secrets/garage__rpc_secret";
        };
        secrets = [ "garage__rpc_secret,uid=${id},gid=${id},mode=0400" ];
        volumes = [
          "${config.sops.templates."garage/garage.toml".path}:/etc/garage.toml:ro"
          "/srv/garage/meta:/var/lib/garage/meta"
          "/cold/garage/data:/var/lib/garage/data"
        ];
        # the image has no shell; a "CMD" prefix makes podman exec this directly
        healthCmd = "CMD /garage health";
      };
    };
  };
}
