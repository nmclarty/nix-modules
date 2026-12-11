{
  lib,
  customLib,
  config,
  ...
}:
let
  inherit (customLib.apps) mkOptions mkUser;
  cfg = config.custom.apps.pocket;
  id = toString cfg.user.id;
in
{
  options.custom.apps.pocket = mkOptions {
    id = 2005;
    name = "pocket";
    tags.default = "v3";
  };

  config = lib.mkIf cfg.enable {
    users = mkUser { inherit (cfg.user) name id; };

    systemd.tmpfiles.rules = [
      "d /srv/pocket 0750 ${id} ${id}"
    ];

    disko.devices.zpool.zroot.datasets."srv/pocket".type = "zfs_fs";
    custom.server.backup.datasets = lib.optional cfg.backup "srv/pocket";

    custom.apps.traefik.routes.pocket = {
      container = "pocket";
      port = 1411;
      public = true;
      homepage = {
        group = "Management";
        name = "Pocket ID";
        icon = "pocket-id.svg";
      };
    };

    virtualisation.quadlet.containers.pocket = {
      containerConfig = {
        image = "ghcr.io/pocket-id/pocket-id:${cfg.tags.default}";
        user = "${id}:${id}";
        environments = {
          APP_URL = "https://pocket.${config.custom.apps.settings.domain}";
          TRUST_PROXY = "true";
          MAXMIND_LICENSE_KEY_FILE = "/run/secrets/pocket__maxmind_licence_key";
          ENCRYPTION_KEY_FILE = "/run/secrets/pocket__encryption_key";
          UI_CONFIG_DISABLED = "true";
          # UI config
          SESSION_DURATION = "131400";
          HOME_PAGE_URL = "/settings/apps";
          EMAILS_VERIFIED = "true";
          ALLOW_USER_SIGNUPS = "withToken";
        };
        secrets = [
          "pocket__maxmind_licence_key,uid=${id},gid=${id},mode=0400"
          "pocket__encryption_key,uid=${id},gid=${id},mode=0400"
        ];
        volumes = [
          "/srv/pocket:/app/data"
          # :U overrides the image's 65532:65532 ownership on /app/cache
          "pocket-cache:/app/cache:U"
        ];
        healthCmd = "CMD /app/pocket-id healthcheck";
      };
    };
  };
}
