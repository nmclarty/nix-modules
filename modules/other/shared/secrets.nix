{
  lib,
  config,
  ...
}:
let
  inherit (lib) mkOption types;
  cfg = config.custom.base.secrets;
  systemPath = cfg.directory + "/${config.networking.hostName}";
in
{
  options.custom.base.secrets = {
    # a path literal; a "${flake}/…" string would copy the whole repo into every closure
    directory = mkOption {
      type = types.path;
    };
    global = mkOption {
      type = types.path;
      default = cfg.directory + "/system.yaml";
    };
    system = mkOption {
      type = types.path;
      default = systemPath + "/system.yaml";
    };
    podman = mkOption {
      type = types.path;
      default = systemPath + "/podman.yaml";
    };
    k3s = mkOption {
      type = types.path;
      default = cfg.directory + "/k3s.yaml";
    };
  };

  config.sops = {
    defaultSopsFile = cfg.global;
    log = [ "secretChanges" ];
    age.keyFile = "/var/lib/sops-nix/key.txt";
  };
}
