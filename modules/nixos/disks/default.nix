{ inputs, ... }:
{ config, lib, ... }:
{
  imports = [
    inputs.disko.nixosModules.disko
    inputs.disko-zfs.nixosModules.default
    inputs.lanzaboote.nixosModules.lanzaboote
    ./root
    ./pools.nix
  ];

  config = lib.mkIf (config.disko.devices.zpool != { }) {
    disko.zfs = {
      enable = lib.mkDefault true;
      # nixos sets this locally on every imported pool root at shutdown
      settings.ignoredProperties = [ "nixos:shutdown-time" ];
    };

    # create and mount new datasets before tmpfiles creates subdirs inside them
    systemd.services = {
      disko-zfs.before = [
        "systemd-tmpfiles-setup.service"
        "systemd-tmpfiles-resetup.service"
      ];
      systemd-tmpfiles-setup.after = [ "disko-zfs.service" ];
      systemd-tmpfiles-resetup.after = [ "disko-zfs.service" ];
    };
  };
}
