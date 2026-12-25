{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.custom.deploy;
  inherit (config.services) k3s;
  k3sServer = k3s.enable && k3s.role == "server";
  nodeReady = [
    (lib.getExe' k3s.package "k3s")
    "kubectl"
    "wait"
    "--for=condition=Ready"
    "node/${config.networking.hostName}"
    "--timeout=60s"
  ];
in
{
  options.custom.deploy = {
    enable = lib.mkEnableOption "upgrades to the signed deploy manifests published in NATS, with this host's nkey seed in the `deploy/seed` secret";
    background = mkOption {
      type = types.bool;
      default = false;
      description = "If the host may be offline when manifests are published, like a workstation, so the publisher doesn't wait for it.";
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

  config = lib.mkIf cfg.enable {
    services.helper-tools.deploy = {
      enable = true;
      settings = {
        nats_url = cfg.natsUrl;
        seed_file = config.sops.secrets."deploy/seed".path;
        signers_file = pkgs.writeText "allowed-signers" cfg.signers;
        # etcd loses quorum if control-plane nodes restart together
        lock = lib.mkIf k3sServer {
          group = "k3s";
          ready_command = nodeReady;
        };
        health_command = lib.mkIf k3sServer nodeReady;
      };
    };
    sops.secrets."deploy/seed".sopsFile = config.custom.base.secrets.system;
  };
}
