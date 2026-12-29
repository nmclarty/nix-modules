{ lib, config, ... }:
let
  inherit (lib) mkIf;
  isServer = config.services.k3s.role == "server";
in
{
  boot.kernelParams = [
    # the kubelet counts ARC as used, so leave headroom before it evicts pods
    "zfs.zfs_arc_sys_free=2147483648"
  ]
  ++ lib.optionals isServer [
    # etcd's fsyncs otherwise stall behind bulk writes on slow disks
    "zfs.zfs_dirty_data_max=${toString (256 * 1024 * 1024)}"
  ];
  # the kubelet mounts nfs volumes with the host's tools
  boot.supportedFilesystems.nfs = true;
  # copy-on-write churn refills the drives' untrimmed space within days
  services.zfs.trim.interval = mkIf isServer "daily";

  disko.devices.zpool.zroot.datasets = {
    # keep containerd images out of zroot/nixos backups
    "nixos/containerd" = {
      type = "zfs_fs";
      options = {
        mountpoint = "/var/lib/rancher/k3s/agent/containerd";
        # image pulls would otherwise push useful data out of the ARC
        primarycache = "metadata";
      };
    };
    # etcd rewrites scattered 4K pages, and each one costs a whole record at the default 128K
    "nixos/etcd" = mkIf isServer {
      type = "zfs_fs";
      options = {
        mountpoint = "/var/lib/rancher/k3s/server/db";
        recordsize = "16K";
        # yeah, I know this is bad. But I'm tired of etcd failing out on my nodes...
        sync = "disabled";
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
