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

  # boot-complete.target is only pulled in while a boot is being counted
  systemd.services.image-health = {
    description = "Check the health of an updated image";
    requiredBy = [ "boot-complete.target" ];
    before = [ "boot-complete.target" ];
    unitConfig.FailureAction = "reboot";
    serviceConfig = {
      Type = "oneshot";
      TimeoutStartSec = "5min";
    };
    # waits for units that are still starting
    script = "systemctl start ${lib.escapeShellArgs healthUnits}";
  };
}
