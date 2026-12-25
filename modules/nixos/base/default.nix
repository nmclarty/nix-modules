{ inputs, ... }:
{ lib, ... }:
let
  inherit (lib) mkEnableOption;
in
{
  imports = with inputs; [
    sops-nix.nixosModules.sops
    helper-tools.nixosModules.deploy
    self.modules.other.shared
    ./deploy.nix
    ./devel.nix
    ./programs.nix
    ./system.nix
    ./users.nix
  ];
  options.custom.base = {
    devel.enable = mkEnableOption "If development tools should be enabled";
  };
}
