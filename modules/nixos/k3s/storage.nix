{ lib, config, ... }:
let
  inherit (lib) mkIf;
in
{
  # the kubelet counts ARC as used, so leave headroom before it evicts pods
  boot.kernelParams = [ "zfs.zfs_arc_sys_free=2147483648" ];

  disko.devices.zpool.zroot.datasets = mkIf config.custom.disks.root.enable {
    # keep containerd images out of zroot/nixos backups
    "nixos/containerd" = {
      type = "zfs_fs";
      options = {
        mountpoint = "/var/lib/rancher/k3s/agent/containerd";
        # image pulls would otherwise push useful data out of the ARC
        primarycache = "metadata";
      };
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
