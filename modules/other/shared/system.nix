{
  lib,
  flake,
  inputs,
  ...
}:
let
  inherit (lib) mapAttrs mapAttrsToList;
  # self would put the whole repo in every closure and change it on every commit
  pinned = removeAttrs inputs [ "self" ];
in
{
  system.configurationRevision = flake.shortRev or flake.dirtyShortRev or "unknown";
  nix = {
    channel.enable = false;
    registry = mapAttrs (_: flake: { inherit flake; }) pinned;
    nixPath = mapAttrsToList (n: _: "${n}=flake:${n}") pinned;
    gc = {
      automatic = true;
      options = "--delete-older-than 30d";
      # schedule in nixos/darwin system.nix
    };
    optimise = {
      automatic = true;
      # schedule in nixos/darwin system.nix
    };
    settings = {
      # allowed-users in nixos/darwin system.nix
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      warn-dirty = false;
      use-xdg-base-directories = true;
    };
  };
}
