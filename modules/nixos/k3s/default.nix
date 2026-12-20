{
  lib,
  options,
  ...
}:
let
  inherit (lib) mkOption types;
in
{
  imports = [
    ./k3s.nix
    ./cilium.nix
    ./tailscale.nix
    ./storage.nix
  ];

  options.custom.k3s = {
    tailnetDomain = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "tail12345.ts.net";
      description = "Tailnet MagicDNS domain used to expose the Kubernetes API as the Tailscale service `k3s`, which nodes without `clusterInit` also join through.";
    };
    cilium = {
      devices = mkOption {
        type = types.str;
        default = "enp+";
        example = "eno+";
        description = "Interfaces Cilium attaches to, with `+` as a wildcard. Must not match `tailscale0`.";
      };
      values = mkOption {
        type = types.attrsOf types.anything;
        default = { };
        description = "Extra values recursively merged into the Cilium Helm chart values.";
      };
    };
  };

  config.assertions = [
    {
      assertion = options.custom ? base;
      message = "The k3s module requires the base module to be imported.";
    }
    {
      assertion = options.custom ? server;
      message = "The k3s module requires the server module to be imported.";
    }
    {
      assertion = options.custom ? disks;
      message = "The k3s module requires the disks module to be imported.";
    }
  ];
}
