{
  lib,
  customLib,
  config,
  ...
}:
let
  inherit (customLib.apps) mkOptions mkUser formats;
  cfg = config.custom.apps.opencloud;
  id = toString cfg.user.id;
  inherit (config.custom.apps.settings) domain;
in
{
  imports = [ ./config.nix ];

  options.custom.apps.opencloud = mkOptions {
    id = 2014;
    name = "opencloud";
    tags.default = "9";
    settings.csp = formats.json;
  };

  config = lib.mkIf cfg.enable {
    users = mkUser { inherit (cfg.user) name id; };

    systemd.tmpfiles.rules = [
      "d /srv/opencloud/config 0750 ${id} ${id}"
      "d /srv/opencloud/data 0750 ${id} ${id}"
    ];

    disko.devices.zpool.zroot.datasets."srv/opencloud".type = "zfs_fs";
    custom.server.backup.datasets = lib.optional cfg.backup "srv/opencloud";

    custom.apps.traefik.routes.opencloud = {
      container = "opencloud";
      port = 9200;
      public = true;
      homepage = {
        group = "Cloud";
        name = "OpenCloud";
        icon = "sh-opencloud.svg";
      };
    };

    virtualisation.quadlet.containers.opencloud.containerConfig = {
      image = "docker.io/opencloudeu/opencloud:${cfg.tags.default}";
      user = "${id}:${id}";
      # opencloud init generates internal secrets on first run and exits non-zero once config exists
      entrypoint = [ "/bin/sh" ];
      exec = [
        "-c"
        "opencloud init --insecure false || true; exec opencloud server"
      ];
      environments = {
        OC_URL = "https://opencloud.${domain}";
        # explicit paths since the custom uid isn't in the container's /etc/passwd
        OC_CONFIG_DIR = "/etc/opencloud";
        OC_BASE_DATA_PATH = "/var/lib/opencloud";
        PROXY_TLS = "false";
        PROXY_CSP_CONFIG_FILE_LOCATION = "/etc/opencloud-csp.yaml";
        # external OIDC (Pocket ID)
        OC_EXCLUDE_RUN_SERVICES = "idp";
        OC_OIDC_ISSUER = "https://pocket.${domain}";
        WEB_OIDC_METADATA_URL = "https://pocket.${domain}/.well-known/openid-configuration";
        WEB_OIDC_SCOPE = "openid profile email groups";
        PROXY_OIDC_REWRITE_WELLKNOWN = "true";
        PROXY_OIDC_ACCESS_TOKEN_VERIFY_METHOD = "none";
        PROXY_AUTOPROVISION_ACCOUNTS = "true";
        PROXY_ROLE_ASSIGNMENT_DRIVER = "oidc";
        PROXY_ROLE_ASSIGNMENT_OIDC_CLAIM = "opencloud_role";
        GRAPH_ASSIGN_DEFAULT_USER_ROLE = "false";
        GRAPH_USERNAME_MATCH = "none";
      };
      secrets = [ "opencloud__oauth__client_id,type=env,target=WEB_OIDC_CLIENT_ID" ];
      volumes = [
        "/srv/opencloud/config:/etc/opencloud"
        "/srv/opencloud/data:/var/lib/opencloud"
        "${config.sops.templates."opencloud/csp.yaml".path}:/etc/opencloud-csp.yaml:ro"
      ];
      healthCmd = "CMD /usr/bin/opencloud proxy health";
    };
  };
}
