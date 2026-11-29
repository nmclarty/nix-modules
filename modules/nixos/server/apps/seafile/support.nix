{ lib, config, ... }:
let
  inherit (config.virtualisation.quadlet) networks;
  cfg = config.custom.apps.seafile;
  id = toString cfg.user.id;
in
{
  config = lib.mkIf cfg.enable {
    systemd.tmpfiles.rules = [ "d /srv/seafile/mariadb 0750 ${id} ${id}" ];

    virtualisation.quadlet = {
      containers = {
        seafile-mariadb = {
          containerConfig = {
            image = "docker.io/library/mariadb:${cfg.tags.mariadb}";
            user = "${id}:${id}";
            environments = {
              MARIADB_AUTO_UPGRADE = "true";
              MARIADB_ROOT_PASSWORD_FILE = "/run/secrets/seafile__mariadb__root_password";
            };
            secrets = [ "seafile__mariadb__root_password,uid=${id},gid=${id},mode=0400" ];
            volumes = [ "/srv/seafile/mariadb:/var/lib/mysql" ];
            networks = [ networks.seafile-support.ref ];
            healthCmd = "healthcheck.sh --connect --mariadbupgrade --innodb_initialized";
          };
        };

        seafile-redis = {
          containerConfig = {
            image = "docker.io/library/redis:${cfg.tags.redis}";
            user = "${id}:${id}";
            entrypoint = [
              "sh"
              "-c"
              # $$ stops systemd from expanding the variable in the unit's ExecStart
              ''exec redis-server --requirepass "$$REDIS_PASSWORD" --save "" --appendonly no''
            ];
            secrets = [ "seafile__redis__password,type=env,target=REDIS_PASSWORD" ];
            networks = [ networks.seafile-support.ref ];
            healthCmd = "redis-cli ping";
          };
        };
      };
    };
  };
}
