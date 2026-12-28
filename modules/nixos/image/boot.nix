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

  # only runs while a boot is being counted, since nothing else pulls in boot-complete.target
  systemd.services.image-health = {
    description = "Check the health of an updated image";
    requiredBy = [ "boot-complete.target" ];
    before = [ "boot-complete.target" ];
    wants = healthUnits;
    unitConfig.FailureAction = "reboot";
    serviceConfig = {
      Type = "oneshot";
      TimeoutStartSec = "5min";
    };
    script = ''
      for unit in ${lib.escapeShellArgs healthUnits}; do
        until systemctl is-active --quiet "$unit"; do
          sleep 2
        done
      done
    '';
  };
}
