{
  lib,
  config,
  pkgs,
  ...
}:
let
  inherit (pkgs.stdenv.hostPlatform) efiArch;
  inherit (config.image.repart.verityStore) partitionIds;
  inherit (config.custom.image) healthUnits;
in
{
  image.repart.partitions.${partitionIds.esp}.contents = {
    "/EFI/BOOT/BOOT${lib.toUpper efiArch}.EFI".source =
      "${config.systemd.package}/lib/systemd/boot/efi/systemd-boot${efiArch}.efi";
    "/loader/loader.conf".source = pkgs.writeText "loader.conf" ''
      timeout 3
      editor no
    '';
  };

  # a boot that hangs would never use up its tries
  boot.kernelParams = [
    "panic=30"
    "boot.panic_on_fail"
  ];

  # only pulled in while a boot is being counted
  systemd.targets.boot-complete = {
    requires = healthUnits;
    after = healthUnits;
    onFailure = [ "reboot.target" ];
    unitConfig.JobTimeoutSec = "5min";
  };
}
