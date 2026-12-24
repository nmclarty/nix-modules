{ lib, config, ... }:
let
  inherit (lib) mkIf;
in
{
  networking = {
    # networkd is needed for tailscale dns
    useNetworkd = true;
    # the tailnet policy decides what can reach each host
    firewall.trustedInterfaces = [ config.services.tailscale.interfaceName ];
  };

  services.tailscale = {
    enable = true;
    openFirewall = true;
    # servers run no openssh, so this is the only way in
    extraSetFlags = [ "--ssh" ];
    # a one-off key placed at install; only read while the node is logged out
    authKeyFile = "/var/lib/tailscale/auth-key";
  };

  systemd.services = {
    tailscaled.serviceConfig.LogLevelMax = "notice";
    # serve fails with "unexpected state: NoState" if tailscaled hasn't finished starting
    tailscale-serve = mkIf config.services.tailscale.serve.enable {
      wants = [ "tailscale-online.target" ];
      after = [ "tailscale-online.target" ];
      # tailscaled keeps the config after the unit is gone, still advertising its services
      serviceConfig.ExecStop = "${lib.getExe config.services.tailscale.package} serve reset";
    };
  };
}
