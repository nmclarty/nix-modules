{
  lib,
  config,
  options,
  modulesPath,
  ...
}:
let
  inherit (lib) mkOption types;
in
{
  imports = [
    (modulesPath + "/profiles/perlless.nix")
    ./k3s.nix
    ./cilium.nix
    ./tailscale.nix
    ./storage.nix
    ./linstor.nix
    ./flux.nix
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
    linstor.enable = lib.mkEnableOption "the host side of LINSTOR";
    flux = {
      url = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "https://github.com/user/repo.git";
        description = "Git repository URL synced by Flux; setting this enables flux-operator.";
      };
      ref = mkOption {
        type = types.str;
        default = "refs/heads/main";
        description = "Git ref synced by Flux.";
      };
      path = mkOption {
        type = types.str;
        default = "k3s";
        description = "Repository path synced by Flux.";
      };
    };
  };

  config.assertions = [
    {
      assertion = config.custom.disks.root.enable;
      message = "The k3s module requires the root disk config, which holds its datasets.";
    }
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
