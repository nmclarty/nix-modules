{
  lib,
  customLib,
  config,
  ...
}:
let
  inherit (customLib.apps) mkSecrets formats;
  cfg = config.custom.apps.traefik;
  inherit (config.custom.apps.settings) domain;
in
{
  config = lib.mkIf cfg.enable {
    sops.secrets = mkSecrets [
      "traefik/porkbun/api_key"
      "traefik/porkbun/secret_key"
    ] config.custom.base.secrets.podman;

    custom.apps.traefik.settings = {
      traefik = {
        global = {
          sendAnonymousUsage = false;
          aliasHeadersStrategy = "delete";
        };
        log.level = "INFO";
        ping.entryPoint = "http";
        metrics.prometheus.entryPoint = "metrics";
        accessLog.filePath = "/data/access.log";

        entryPoints = {
          http = {
            address = ":80";
            http.redirections.entryPoint = {
              to = "https";
              scheme = "https";
              permanent = true;
            };
          };
          https = {
            address = ":443";
            asDefault = true;
            http = {
              middlewares = [ "security@file" ];
              tls = {
                certResolver = "porkbun";
                domains = [
                  {
                    main = domain;
                    sans = [ "*.${domain}" ];
                  }
                ];
              };
            };
            # fix for immich timeouts
            transport.respondingTimeouts.readTimeout = "0s";
          };
          metrics.address = ":8082";
        };

        providers.file.filename = "/etc/traefik/dynamic.yaml";

        api = {
          dashboard = true;
          disabledashboardad = true;
        };

        certificatesResolvers.porkbun.acme = {
          storage = "/data/acme.json";
          dnsChallenge.provider = "porkbun";
        };
      };

      dynamic.http.middlewares.security.headers = {
        contentTypeNosniff = true;
        customFrameOptionsValue = "SAMEORIGIN";
        stsSeconds = 63072000;
        stsIncludeSubdomains = true;
        referrerPolicy = "strict-origin-when-cross-origin";
        customResponseHeaders = {
          server = "";
          x-powered-by = "";
        };
      };

      # ddns-updater breaks with multiple domains in one entry, so list each separately
      ddns-updater.settings =
        map
          (k: {
            inherit (k) domain ip_version;
            provider = "porkbun";
            api_key = config.sops.placeholder."traefik/porkbun/api_key";
            secret_api_key = config.sops.placeholder."traefik/porkbun/secret_key";
          })
          [
            {
              domain = "*.${domain}";
              ip_version = "ipv4";
            }
            {
              inherit domain;
              ip_version = "ipv4";
            }
          ];
    };

    sops.templates = {
      "traefik/traefik.yaml" = {
        restartUnits = [ "traefik.service" ];
        owner = cfg.user.name;
        content = formats.json.render cfg.settings.traefik;
      };

      "traefik/dynamic.yaml" = {
        restartUnits = [ "traefik.service" ];
        owner = cfg.user.name;
        content = formats.json.render cfg.settings.dynamic;
      };

      "ddns-updater/config.json" = {
        restartUnits = [ "ddns-updater.service" ];
        owner = cfg.user.name;
        content = formats.json.render cfg.settings.ddns-updater;
      };
    };
  };
}
