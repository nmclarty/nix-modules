{ flake, ... }:
{
  imports = [ flake.nixosModules.disks ];

  nixpkgs.hostPlatform = "x86_64-linux";
  system.stateVersion = "26.05";

  custom = {
    disks = {
      root = {
        enable = true;
        devices = [
          "/dev/nvme0n1"
          "/dev/nvme1n1"
        ];
      };
      pools.cold = {
        enable = true;
        devices = [
          "/dev/sda"
          "/dev/sdb"
        ];
      };
    };
  };
}
