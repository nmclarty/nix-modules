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
      # applied in order, so the uki has to come last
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

    # a failed version still counts as newer, so this would keep rebooting
    systemd.services.systemd-sysupdate-reboot.serviceConfig.ExecCondition =
      pkgs.writeShellScript "no-failed-update" ''
        ! ls /boot/EFI/Linux/*+0-*.efi 2>/dev/null
      '';

    environment.etc."systemd/import-pubring.gpg".source = cfg.update.keyring;
  };
}
