{
  lib,
  customLib,
  config,
  ...
}:
let
  inherit (customLib.apps) formats;
  cfg = config.custom.apps.opencloud;
  inherit (config.custom.apps.settings) domain;
in
{
  config = lib.mkIf cfg.enable {
    # merged into OpenCloud's built-in CSP to permit Pocket ID OIDC requests
    custom.apps.opencloud.settings.csp.directives = {
      connect-src = [
        "https://pocket.${domain}/"
        "wss://pocket.${domain}"
      ];
      frame-src = [ "https://pocket.${domain}/" ];
      script-src = [ "https://pocket.${domain}/" ];
    };

    sops.templates."opencloud/csp.yaml" = {
      restartUnits = [ "opencloud.service" ];
      owner = cfg.user.name;
      content = formats.json.render cfg.settings.csp;
    };
  };
}
