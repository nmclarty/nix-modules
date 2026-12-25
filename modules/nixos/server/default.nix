{ inputs, ... }:
{
  lib,
  config,
  options,
  ...
}:
let
  inherit (lib) mkOption types;
in
{
  imports = with inputs; [
    helper-tools.nixosModules.backup
    helper-tools.nixosModules.deploy
    ./backup.nix
    ./deploy.nix
    ./system.nix
    ./tailscale.nix
    ./ups.nix
    ./beszel.nix
    ./alloy.nix
  ];
  options.custom.server = {
    alloy = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "If alloy should be enabled to ship journald logs to loki and host metrics to prometheus.";
      };
      smartctl = mkOption {
        type = types.bool;
        default = true;
        description = "If SMART disk metrics should be exported and scraped by alloy.";
      };
      scrapeInterval = mkOption {
        type = types.str;
        default = "60s";
        description = "It must be the same for all alloy instances and grafana.";
      };
      scrapes = mkOption {
        type = types.attrsOf (
          types.submodule {
            options = {
              address = mkOption {
                type = types.str;
                description = "The host:port to scrape.";
              };
              metricsPath = mkOption {
                type = types.str;
                default = "/metrics";
                description = "The path metrics are served on.";
              };
            };
          }
        );
        default = { };
        description = "Extra prometheus endpoints for alloy to scrape and push, keyed by job name.";
      };
      externalLabels = mkOption {
        type = types.attrsOf types.str;
        default = { };
        description = "Labels added to every metric this host pushes.";
      };
    };
    dashboards = mkOption {
      type = types.attrsOf (
        types.submodule {
          options = {
            url = mkOption {
              type = types.str;
              description = "Where to fetch the dashboard JSON from.";
            };
            hash = mkOption {
              type = types.str;
              description = "The hash of the fetched file.";
            };
            replacements = mkOption {
              type = types.attrsOf types.str;
              default = { };
              example = {
                "\${DS_PROMETHEUS}" = "prometheus";
              };
              description = "Strings to replace in the JSON, such as datasource placeholders that grafana's file provisioning leaves unresolved.";
            };
          };
        }
      );
      default = { };
      description = "Grafana dashboards for this host's apps, keyed by name, for whichever host runs grafana to provision.";
    };
    backup = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "If snapshots and restic backups should be enabled.";
      };
      remote = mkOption {
        type = types.str;
        example = "s3:https://s3.example.com/bucket";
        description = "The offsite restic repository, reached with the restic/access_key and restic/secret_key secrets.";
      };
      datasets = mkOption {
        type = types.listOf types.str;
        default = [ ];
        example = [ "srv/immich" ];
        description = "Extra zroot datasets to snapshot and back up alongside nixos.";
      };
      keepRunning = mkOption {
        type = types.listOf (
          types.enum (
            lib.attrNames (
              if config.virtualisation ? quadlet then config.virtualisation.quadlet.containers else { }
            )
          )
        );
        default = [ ];
        example = [ "traefik" ];
        description = "Containers the backup leaves running instead of stopping them while it snapshots. Anything that requires a stopped container is stopped with it and not restarted.";
      };
    };
    beszel = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "If beszel monitoring agent should be enabled.";
      };
    };
    deploy = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "If the host should upgrade itself to the signed deploy manifests published in NATS, with its nkey seed in the `deploy/seed` secret.";
      };
      natsUrl = mkOption {
        type = types.str;
        example = "nats://nats:4222";
        description = "NATS server holding the deploy buckets.";
      };
      publicKey = mkOption {
        type = types.str;
        description = "Public half of this host's nkey, for the NATS server's authorization.";
      };
      signers = mkOption {
        type = types.lines;
        example = ''deploy namespaces="nixos-deploy" ssh-ed25519 AAAA…'';
        description = "ssh-keygen allowed_signers lines trusted to sign manifests.";
      };
    };
    ups = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "If ups monitoring should be enabled.";
      };
      mode = mkOption {
        type = types.enum [
          "client"
          "server"
        ];
        default = "client";
        description = "If this machine should be a client or server.";
      };
    };
  };

  config = {
    _module.args.customLib = inputs.self.lib;
    assertions = [
      {
        assertion = options.custom ? base;
        message = "The server module requires the base module to be imported.";
      }
    ];
  };
}
