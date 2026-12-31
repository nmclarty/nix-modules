{ lib, config, ... }:
{
  config = lib.mkIf config.custom.k3s.linstor.enable {
    boot = {
      extraModulePackages = [ config.boot.kernelPackages.drbd ];
      kernelModules = [
        "drbd"
        "drbd_transport_tcp"
      ];
      # drbdadm only exists inside the satellite container
      extraModprobeConfig = "options drbd usermode_helper=disabled";
    };

    disko.devices.zpool.zroot.datasets.linstor = {
      type = "zfs_fs";
      options = {
        mountpoint = "none";
        # zvol filesystems already use the Linux page cache, so data in ARC double-caches
        primarycache = "metadata";
      };
    };
  };
}
