{ config, ... }:
let
  inherit (config.image.repart.verityStore) partitionIds;
  inherit (config.custom.image) storeSize;
  # sysupdate reads the installed version from the store partitions' labels
  label = "${config.system.image.id}_${config.system.image.version}";

  fixedSize = size: {
    SizeMinBytes = size;
    SizeMaxBytes = size;
  };
  esp = fixedSize "1G" // {
    Type = "esp";
  };
  # enough hashes for a 16G store
  veritySize = fixedSize "128M";
in
{
  # what the image ships with: the ESP and one store, as small as possible
  image.repart = {
    enable = true;
    split = true;
    verityStore.enable = true;
    partitions = {
      ${partitionIds.esp}.repartConfig = esp // {
        Format = "vfat";
        Label = "esp";
        SplitName = "-";
      };
      # full size from the start, since the store right after it leaves no room to grow
      ${partitionIds.store-verity}.repartConfig = veritySize // {
        Label = label;
        Minimize = "off";
        SplitName = "store-verity.%U";
      };
      ${partitionIds.store}.repartConfig = {
        Label = label;
        Compression = "zstd";
        SplitName = "store.%U";
      };
    };
  };

  # what the disk looks like after first boot
  boot.initrd = {
    supportedFilesystems.ext4 = true;
    systemd.repart.enable = true;
  };
  systemd.repart.partitions = {
    "00-esp" = esp;
    "10-store-verity-a" = veritySize // {
      Type = "usr-verity";
    };
    "20-store-a" = fixedSize storeSize // {
      Type = "usr";
    };
    "30-store-verity-b" = veritySize // {
      Type = "usr-verity";
      Label = "_empty";
    };
    "40-store-b" = fixedSize storeSize // {
      Type = "usr";
      Label = "_empty";
    };
    "50-var" = {
      Type = "linux-generic";
      Label = "var";
      Format = "ext4";
      SizeMinBytes = "1G";
    };
  };

  fileSystems = {
    "/" = {
      fsType = "tmpfs";
      options = [ "mode=0755" ];
    };
    "/boot" = {
      device = "/dev/disk/by-partlabel/esp";
      fsType = "vfat";
      options = [ "umask=0077" ];
    };
    "/var" = {
      device = "/dev/disk/by-partlabel/var";
      fsType = "ext4";
      autoResize = true;
    };
  };
}
