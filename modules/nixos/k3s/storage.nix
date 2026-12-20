{ lib, config, ... }:
let
  inherit (lib) mkIf;
in
{
  disko.devices.zpool.zroot.datasets = mkIf config.custom.disks.root.enable {
    # keep containerd state out of zroot/nixos backups
    "nixos/k3s" = {
      type = "zfs_fs";
      options.mountpoint = "/var/lib/rancher/k3s";
    };
    openebs = {
      type = "zfs_fs";
      options.mountpoint = "none";
    };
  };

  systemd.services.k3s = mkIf config.disko.zfs.enable {
    after = [ "disko-zfs.service" ];
    requires = [ "disko-zfs.service" ];
  };
}
