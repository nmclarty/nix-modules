{
  lib,
  config,
  ...
}:
{
  config = lib.mkIf config.custom.server.beszel.enable {
    services.beszel.agent = {
      enable = true;
      smartmon.enable = lib.mkDefault true;
      environment = {
        # the tailscale service, wherever it's hosted
        HUB_URL = "http://beszel:8090";
        NICS = "-podman*,tailscale*";
      };
      environmentFile = config.sops.templates."beszel/agent".path;
    };

    sops = {
      secrets = {
        "beszel/key" = { };
        "beszel/token" = { };
      };
      templates."beszel/agent" = {
        restartUnits = [ "beszel-agent.service" ];
        content = ''
          KEY="${config.sops.placeholder."beszel/key"}"
          TOKEN="${config.sops.placeholder."beszel/token"}"
        '';
      };
    };
  };
}
