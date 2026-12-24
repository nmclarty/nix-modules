{
  lib,
  customLib,
  pkgs,
  config,
  ...
}:
let
  inherit (customLib.apps) mkSecrets;
  cfg = config.custom.server.deploy;
  k3s = config.services.k3s;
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
    sops.secrets = mkSecrets [ "deploy/seed" ] config.custom.base.secrets.system;
  };
}
