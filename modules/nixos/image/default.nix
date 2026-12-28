{
  lib,
  config,
  modulesPath,
  ...
}:
let
  inherit (lib) mkOption types;
in
{
  imports = [
    (modulesPath + "/image/repart.nix")
    (modulesPath + "/profiles/image-based-appliance.nix")
    (modulesPath + "/profiles/perlless.nix")
    ./layout.nix
    ./boot.nix
    ./update.nix
    ./publish.nix
  ];

  options.custom.image = {
    storeSize = mkOption {
      type = types.str;
      default = "4G";
      description = "Size of each of the two store partitions. Can't be changed once a host is installed.";
    };
    healthUnits = mkOption {
      type = types.listOf types.str;
      default = [ "multi-user.target" ];
      description = "Units that must become active on an update's first boot. If they don't, the host reboots, and falls back to the previous version after three tries.";
    };
    update = {
      url = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "https://images.example.com/host/";
        description = "Where to fetch updates from, which serves the files in `system.build.imageUpdate` with a signed SHA256SUMS. Null disables updates.";
      };
      keyring = mkOption {
        type = types.path;
        description = "GPG public key that signs SHA256SUMS.";
      };
    };
  };

  config = {
    system.image.id = lib.mkDefault config.networking.hostName;

    assertions = [
      {
        assertion = config.system.image.version != null;
        message = "The image module requires system.image.version, which updates are ordered by.";
      }
      {
        assertion = config.environment.etc ? machine-id;
        message = "The image module requires a declared machine-id, since /etc is reset on every boot.";
      }
    ];
  };
}
