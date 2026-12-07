{ inputs, ... }:
{ lib, ... }:
let
  inherit (lib) mkEnableOption;
in
{
  imports = with inputs; [
    sops-nix.nixosModules.sops
    self.modules.other.shared
    ./devel.nix
    ./programs.nix
    ./system.nix
    ./users.nix
  ];
  options.custom.base = {
    devel.enable = mkEnableOption "If development tools should be enabled";
  };
}
