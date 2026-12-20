{ lib, config, ... }:
let
  inherit (lib) mkIf mkMerge;
  cfg = config.services.k3s;
  domain = config.custom.k3s.tailnetDomain;
in
{
  config = mkIf (domain != null) (mkMerge [
    {
      services.k3s.serverAddr = mkIf (!cfg.clusterInit) "https://k3s.${domain}:6443";
    }

    (mkIf (cfg.role == "server") {
      services = {
        k3s.extraFlags = [
          "--tls-san=k3s"
          "--tls-san=k3s.${domain}"
        ];

        tailscale.serve = {
          enable = true;
          services.k3s.endpoints."tcp:6443" = "tcp://127.0.0.1:6443";
        };
      };
    })
  ]);
}
