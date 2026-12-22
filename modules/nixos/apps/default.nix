{ inputs, ... }:
{
  lib,
  config,
  options,
  ...
}:
let
  inherit (lib)
    any
    attrValues
    mkOption
    types
    ;
in
{
  imports = [
    inputs.quadlet-nix.nixosModules.quadlet
    inputs.helper-tools.nixosModules.secret
    ./podman.nix
    ./quadlet.nix
    ./beszel
    ./forgejo
    ./garage
    ./grafana
    ./homepage
    ./immich
    ./jellyfin
    ./librespeed
    ./opencloud
    ./pocket
    ./restic
    ./seafile
    ./tinyauth
    ./traefik
  ];

  options.custom.apps = {
    enable = mkOption {
      type = types.bool;
      # skip this option itself, since its default reads the others
      default = any (app: app.enable or false) (attrValues (removeAttrs config.custom.apps [ "enable" ]));
      defaultText = "true if any app is enabled";
      description = "If shared app infrastructure (podman) should be enabled.";
    };
    settings = {
      domain = mkOption {
        type = types.str;
        default = "example.com";
        description = "The domain name to use for all apps.";
      };
    };
  };

  config.assertions = [
    {
      assertion = options.custom ? base;
      message = "The apps module requires the base module to be imported.";
    }
    {
      assertion = options.custom ? server;
      message = "The apps module requires the server module to be imported.";
    }
    {
      assertion = options.custom ? disks;
      message = "The apps module requires the disks module to be imported.";
    }
    {
      assertion = config.custom.disks.root.enable;
      message = "The apps module requires the root disk config, which holds its datasets.";
    }
  ];
}
