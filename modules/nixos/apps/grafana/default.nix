{
  lib,
  pkgs,
  customLib,
  config,
  options,
  ...
}:
let
  inherit (customLib.apps) mkOptions mkUser formats;
  inherit (config.virtualisation.quadlet) networks;
  cfg = config.custom.apps.grafana;
  id = toString cfg.user.id;

  # written as real files, since the container can't follow symlinks into the store
  dashboards = pkgs.runCommand "grafana-dashboards" { } ''
    mkdir $out
    ${lib.concatStrings (
      lib.mapAttrsToList (name: d: ''
        substitute ${pkgs.fetchurl { inherit (d) url hash; }} $out/${name}.json ${
          lib.concatStringsSep " " (
            lib.mapAttrsToList (
              from: to: "--replace-fail ${lib.escapeShellArg from} ${lib.escapeShellArg to}"
            ) d.replacements
          )
        }
      '') cfg.dashboards
    )}
  '';
  dashboardProviders = pkgs.writeText "dashboards.yaml" (
    builtins.toJSON {
      apiVersion = 1;
      providers = [
        {
          name = "nix";
          folder = "Apps";
          options.path = "/etc/grafana/dashboards";
        }
      ];
    }
  );
in
{
  imports = [
    ./config.nix
    ./support.nix
  ];
  options.custom.apps.grafana =
    mkOptions {
      id = 2012;
      name = "grafana";
      tags = {
        default = "13.3";
        loki = "3";
        prometheus = "v3";
        mcp = "latest";
        caddy = "2";
      };
      settings = {
        grafana = formats.ini;
        datasources = formats.json;
        loki = formats.json;
        ingest = formats.json;
      };
    }
    // {
      dashboards = lib.mkOption {
        inherit (options.custom.server.dashboards) type;
        default = config.custom.server.dashboards;
        defaultText = lib.literalExpression "config.custom.server.dashboards";
        description = "Dashboards to provision into the Apps folder. Set it to every host's custom.server.dashboards to include apps running elsewhere.";
      };
    };

  config = lib.mkIf cfg.enable {
    users = mkUser { inherit (cfg.user) name id; };

    systemd.tmpfiles.rules = [
      "d /srv/grafana/data 0750 ${id} ${id}"
      "d /srv/grafana/loki 0750 ${id} ${id}"
      "d /srv/grafana/prometheus 0750 ${id} ${id}"
    ];

    disko.devices.zpool.zroot.datasets."srv/grafana".type = "zfs_fs";
    custom.server.backup.datasets = lib.optional cfg.backup "srv/grafana";

    custom.apps.traefik.routes.grafana = {
      container = "grafana";
      port = 3000;
      public = true;
      homepage.group = "Management";
    };

    virtualisation.quadlet = {
      containers.grafana.containerConfig = {
        image = "docker.io/grafana/grafana:${cfg.tags.default}";
        user = "${id}:${id}";
        volumes = [
          "${config.sops.templates."grafana/grafana.ini".path}:/etc/grafana/grafana.ini:ro"
          "${
            config.sops.templates."grafana/datasources.yaml".path
          }:/etc/grafana/provisioning/datasources/datasources.yaml:ro"
          "${dashboardProviders}:/etc/grafana/provisioning/dashboards/dashboards.yaml:ro"
          "${dashboards}:/etc/grafana/dashboards:ro"
          "/srv/grafana/data:/var/lib/grafana"
        ];
        networks = [ networks.grafana-support.ref ];
        healthCmd = "wget -O /dev/null -q -T 5 http://127.0.0.1:3000/api/health";
      };
      networks.grafana-support = { };
    };
  };
}
