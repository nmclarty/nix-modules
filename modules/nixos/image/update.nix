{
  lib,
  config,
  pkgs,
  ...
}:
let
  inherit (config.system.image) id;
  cfg = config.custom.image;

  mkTransfer = file: target: {
    # never overwrite the running version
    Transfer.ProtectVersion = "%A";
    Source = {
      Type = "url-file";
      Path = cfg.update.url;
      MatchPattern = file;
    };
    Target = target // {
      InstancesMax = 2;
    };
  };
  mkPartition =
    name: type:
    mkTransfer "${id}_@v.${name}.@u.raw.zst" {
      Type = "partition";
      Path = "auto";
      MatchPattern = "${id}_@v";
      MatchPartitionType = type;
    };
in
{
  config = lib.mkIf (cfg.update.url != null) {
    systemd.sysupdate = {
      enable = true;
      # applied in order, so a version only becomes bootable once its store is written
      transfers = {
        "10-store-verity" = mkPartition "store-verity" "usr-verity";
        "20-store" = mkPartition "store" "usr";
        "30-uki" = mkTransfer "${id}_@v.efi" {
          Type = "regular-file";
          Path = "/EFI/Linux";
          PathRelativeTo = "boot";
          MatchPattern = [
            "${id}_@v+@l-@d.efi"
            "${id}_@v+@l.efi"
            "${id}_@v.efi"
          ];
          Mode = "0444";
          TriesLeft = 3;
          TriesDone = 0;
        };
      };
    };

    # after a fallback, the failed version still counts as newer, so this would reboot every time
    systemd.services.systemd-sysupdate-reboot.serviceConfig.ExecCondition =
      pkgs.writeShellScript "no-failed-update" ''
        ! ls /boot/EFI/Linux/*+0-*.efi 2>/dev/null
      '';

    environment.etc."systemd/import-pubring.gpg".source = cfg.update.keyring;
  };
}
