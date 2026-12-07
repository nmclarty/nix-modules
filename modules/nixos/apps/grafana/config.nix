{
  lib,
  customLib,
  config,
  ...
}:
let
  inherit (customLib.apps) mkSecrets formats;
  cfg = config.custom.apps.grafana;
  inherit (config.custom.apps.settings) domain;

  # only the push paths are proxied, so the backends' query and admin apis stay unreachable
  mkPush = path: upstream: {
    match = [
      {
        method = [ "POST" ];
        path = [ path ];
      }
    ];
    handle = [
      {
        handler = "reverse_proxy";
        upstreams = [ { dial = upstream; } ];
      }
    ];
    terminal = true;
  };
in
{
  config = lib.mkIf cfg.enable {
    sops.secrets = mkSecrets [
      "grafana/oauth/client_id"
      "grafana/oauth/client_secret"
    ] config.custom.base.secrets.podman;

    custom.apps.grafana.settings = {
      grafana = {
        server.root_url = "https://grafana.${domain}";
        log.level = "warn";
        analytics = {
          reporting_enabled = false;
          check_for_updates = false;
          check_for_plugin_updates = false;
        };
        # otherwise an admin/admin user is created
        security.disable_initial_admin_creation = true;
        # only allow sso logins through pocket id
        auth.disable_login_form = true;
        "auth.generic_oauth" = {
          enabled = true;
          auto_login = true;
          name = "Pocket ID";
          # grafana's ini parser cuts values at # or ; unless they're triple-quoted
          client_id = ''"""${config.sops.placeholder."grafana/oauth/client_id"}"""'';
          client_secret = ''"""${config.sops.placeholder."grafana/oauth/client_secret"}"""'';
          auth_url = "https://pocket.${domain}/authorize";
          token_url = "https://pocket.${domain}/api/oidc/token";
          api_url = "https://pocket.${domain}/api/oidc/userinfo";
          scopes = "openid email profile groups";
          use_pkce = true;
          role_attribute_path = "contains(groups[*], 'admin') && 'GrafanaAdmin' || 'Viewer'";
          allow_assign_grafana_admin = true;
        };
      };

      datasources = {
        apiVersion = 1;
        datasources = [
          {
            name = "Loki";
            type = "loki";
            url = "http://grafana-loki:3100";
            isDefault = true;
            # drilldown-limits skips loki's default tenant injection
            jsonData.httpHeaderName1 = "X-Scope-OrgID";
            secureJsonData.httpHeaderValue1 = "fake";
          }
          {
            name = "Prometheus";
            type = "prometheus";
            uid = "prometheus";
            url = "http://grafana-prometheus:9090";
            jsonData.timeInterval = config.custom.server.alloy.scrapeInterval;
          }
        ];
      };

      loki = {
        auth_enabled = false;
        server = {
          http_listen_port = 3100;
          log_level = "warn";
        };
        common = {
          instance_addr = "127.0.0.1";
          path_prefix = "/loki";
          storage.filesystem = {
            chunks_directory = "/loki/chunks";
            rules_directory = "/loki/rules";
          };
          replication_factor = 1;
          ring.kvstore.store = "inmemory";
        };
        schema_config.configs = [
          {
            from = "2020-10-24";
            store = "tsdb";
            object_store = "filesystem";
            schema = "v13";
            index = {
              prefix = "index_";
              period = "24h";
            };
          }
        ];
        compactor = {
          retention_enabled = true;
          delete_request_store = "filesystem";
        };
        limits_config = {
          retention_period = "30d";
          # delete_request_store, which retention needs, would otherwise enable loki's log deletion api
          deletion_mode = "disabled";
        };
        # needed by grafana's logs drilldown
        pattern_ingester.enabled = true;
        analytics.reporting_enabled = false;
      };

      ingest = {
        admin = {
          disabled = true;
          config.persist = false;
        };
        logging.logs.default.level = "WARN";
        apps.http.servers.ingest = {
          listen = [ ":8080" ];
          routes = [
            (mkPush "/loki/api/v1/push" "grafana-loki:3100")
            (mkPush "/api/v1/write" "grafana-prometheus:9090")
            {
              handle = [
                {
                  handler = "static_response";
                  status_code = 403;
                }
              ];
            }
          ];
        };
      };
    };

    sops.templates = {
      "grafana/grafana.ini" = {
        restartUnits = [ "grafana.service" ];
        owner = cfg.user.name;
        content = formats.ini.render cfg.settings.grafana;
      };

      "grafana/datasources.yaml" = {
        restartUnits = [ "grafana.service" ];
        owner = cfg.user.name;
        content = formats.json.render cfg.settings.datasources;
      };

      "grafana/loki.yaml" = {
        restartUnits = [ "grafana-loki.service" ];
        owner = cfg.user.name;
        content = formats.json.render cfg.settings.loki;
      };
    };
  };
}
