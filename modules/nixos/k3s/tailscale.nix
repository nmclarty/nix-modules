{ lib, config, ... }:
let
  inherit (lib) mkIf;
  domain = config.custom.k3s.tailnetDomain;
in
{
  config = mkIf (config.services.k3s.role == "server" && domain != null) {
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
  };
}
