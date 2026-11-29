{
  lib,
  customLib,
  config,
  ...
}:
let
  inherit (customLib.apps) mkOptions mkUser mkDeps;
  inherit (config.virtualisation.quadlet) containers networks;
  cfg = config.custom.apps.seafile;
  id = toString cfg.user.id;
in
{
  imports = [
    ./support.nix
    ./config.nix
  ];
  options.custom.apps.seafile = mkOptions {
    id = 2003;
    name = "seafile";
    tags = {
      default = "13.0-latest";
      redis = "8.2";
      mariadb = "10.11";
    };
  };

  config = lib.mkIf cfg.enable {
    # user
    users = mkUser { inherit (cfg.user) name id; };

    # dirs
    systemd.tmpfiles.rules = [
      # with userns=auto only the container's root is the app's user, so the other
      # users inside (like nginx's workers) rely on these being world-readable
      "d /srv/seafile/logs 0755 ${id} ${id}"
      "d /srv/seafile/nginx 0755 ${id} ${id}"
      "d /srv/seafile/data 0755 ${id} ${id}"
      "d /srv/seafile/data/logs 0755 ${id} ${id}"
    ];

    custom.apps.traefik = {
      routes = {
        seafile = {
          container = "seafile";
          port = 80;
          public = true;
          middlewares = [ "seafile-sso-redirect" ];
          homepage.group = "Cloud";
        };
        seafile-notification = {
          container = "seafile-notification";
          port = 8083;
          public = true;
          rule = "Host(`seafile.${config.custom.apps.settings.domain}`) && PathPrefix(`/notification`)";
        };
      };
      # hide the seafile login page and go straight to SSO (since every user uses Pocket ID)
      settings.dynamic.http.middlewares.seafile-sso-redirect.redirectRegex = {
        regex = "^(https?://[^/]+)/accounts/login(.*)$";
        replacement = "\${1}/oauth/login\${2}";
        permanent = true;
      };
    };

    # containers
    virtualisation.quadlet = {
      containers = {
        seafile = {
          containerConfig = {
            image = "docker.io/seafileltd/seafile-mc:${cfg.tags.default}";
            userns = "auto:uidmapping=0:${id}:1,gidmapping=0:${id}:1";
            environments = rec {
              SEAFILE_MYSQL_DB_HOST = "seafile-mariadb";
              SEAFILE_MYSQL_DB_PORT = "3306";
              SEAFILE_MYSQL_DB_USER = "seafile";
              SEAFILE_MYSQL_DB_CCNET_DB_NAME = "ccnet_db";
              SEAFILE_MYSQL_DB_SEAFILE_DB_NAME = "seafile_db";
              SEAFILE_MYSQL_DB_SEAHUB_DB_NAME = "seahub_db";
              SEAFILE_SERVER_HOSTNAME = "seafile.${config.custom.apps.settings.domain}";
              SEAFILE_SERVER_PROTOCOL = "https";
              SITE_ROOT = "/";
              NON_ROOT = "false";
              SEAFILE_LOG_TO_STDOUT = "true";
              ENABLE_SEADOC = "false";
              SEADOC_SERVER_URL = "${SEAFILE_SERVER_PROTOCOL}://${SEAFILE_SERVER_HOSTNAME}/sdoc-server";
              CACHE_PROVIDER = "redis";
              REDIS_HOST = "seafile-redis";
              REDIS_PORT = "6379";
              ENABLE_NOTIFICATION_SERVER = "true";
              INNER_NOTIFICATION_SERVER_URL = "http://seafile-notification:8083";
              NOTIFICATION_SERVER_URL = "${SEAFILE_SERVER_PROTOCOL}://${SEAFILE_SERVER_HOSTNAME}/notification";
              ENABLE_SEAFILE_AI = "false";
              SEAFILE_AI_SERVER_URL = "http://seafile-ai:8888";
              MD_FILE_COUNT_LIMIT = "100000";
            };
            secrets = [
              "seafile__mariadb__root_password,type=env,target=INIT_SEAFILE_MYSQL_ROOT_PASSWORD"
              "seafile__mariadb__password,type=env,target=SEAFILE_MYSQL_DB_PASSWORD"
              "seafile__admin_email,type=env,target=INIT_SEAFILE_ADMIN_EMAIL"
              "seafile__admin_password,type=env,target=INIT_SEAFILE_ADMIN_PASSWORD"
              "seafile__jwt_private_key,type=env,target=JWT_PRIVATE_KEY"
              "seafile__redis__password,type=env,target=REDIS_PASSWORD"
            ];
            volumes = [
              "/srv/seafile/logs:/shared/logs"
              "/srv/seafile/nginx:/shared/nginx"
              "/srv/seafile/data:/shared/seafile"
              # logrotate recreates logs as non-root container users, which land in the
              # userns=auto range; that range can change between starts, leaving the
              # files owned by an unmapped uid that nginx can no longer open
              "/srv/seafile/data/logs:/shared/seafile/logs:U"
              "${config.sops.templates."seafile/seafile.conf".path}:/shared/seafile/conf/seafile.conf:ro"
              "${
                config.sops.templates."seafile/seahub_settings.py".path
              }:/shared/seafile/conf/seahub_settings.py:ro"
              "${config.sops.templates."seafile/seafevents.conf".path}:/shared/seafile/conf/seafevents.conf:ro"
              "${config.sops.templates."seafile/seafdav.conf".path}:/shared/seafile/conf/seafdav.conf:ro"
              "${config.sops.templates."seafile/gunicorn.conf.py".path}:/shared/seafile/conf/gunicorn.conf.py:ro"
            ];
            networks = [ networks.seafile-support.ref ];
            healthCmd = "wget -O - -q -T 5 127.0.0.1:80/api2/ping";
          };
          unitConfig = mkDeps [
            containers.seafile-mariadb.ref
            containers.seafile-redis.ref
          ];
        };

        seafile-notification = {
          containerConfig = {
            image = "docker.io/seafileltd/notification-server:${cfg.tags.default}";
            userns = "auto:uidmapping=0:${id}:1,gidmapping=0:${id}:1";
            environments = {
              SEAFILE_MYSQL_DB_HOST = "seafile-mariadb";
              SEAFILE_MYSQL_DB_PORT = "3306";
              SEAFILE_MYSQL_DB_USER = "seafile";
              SEAFILE_MYSQL_DB_CCNET_DB_NAME = "ccnet_db";
              SEAFILE_MYSQL_DB_SEAFILE_DB_NAME = "seafile_db";
              SEAFILE_LOG_TO_STDOUT = "true";
              NOTIFICATION_SERVER_LOG_LEVEL = "info";
            };
            secrets = [
              "seafile__mariadb__password,type=env,target=SEAFILE_MYSQL_DB_PASSWORD"
              "seafile__jwt_private_key,type=env,target=JWT_PRIVATE_KEY"
            ];
            volumes = [ "/srv/seafile/data/logs:/shared/seafile/logs:U" ];
            networks = [ networks.seafile-support.ref ];
            healthCmd = "bash -c 'echo -n > /dev/tcp/127.0.0.1/8083'";
          };
          unitConfig = mkDeps [ containers.seafile-mariadb.ref ];
        };
      };

      networks.seafile-support = { };
    };
  };
}
