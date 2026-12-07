{ inputs, ... }:
let
  inherit (inputs.nixpkgs.lib)
    mkEnableOption
    mkOption
    types
    filterAttrs
    mapAttrs
    generators
    ;
in
{
  # Helpers to reduce duplication for server app modules
  apps = rec {
    # Config file formats for app settings, rendered to strings so they work as sops template content
    formats = {
      # also used for yaml, since json is valid yaml
      json = {
        type =
          let
            value =
              types.nullOr (
                types.oneOf [
                  types.bool
                  types.int
                  types.float
                  types.str
                  types.path
                  (types.attrsOf value)
                  (types.listOf value)
                ]
              )
              // {
                description = "JSON value";
              };
          in
          types.attrsOf value;
        render = builtins.toJSON;
      };
      ini = {
        type = types.attrsOf (
          types.attrsOf (
            types.oneOf [
              types.bool
              types.int
              types.float
              types.str
            ]
          )
        );
        render = generators.toINI { };
      };
    };

    # Creates system user and group
    # - name (of the user)
    # - id (uid/gid of the user)
    mkUser =
      { name, id }:
      {
        users.${name} = {
          isSystemUser = true;
          description = "${name} container user";
          group = name;
          uid = id;
        };
        groups.${name}.gid = id;
      };

    # Creates standard option set
    # - name (of the user)
    # - id (uid/gid of the user)
    # - tags (container registry tags to use, "tags.default" is expected)
    # - autoStart (start automatically instead of user-interactively)
    # - backup (include /srv/<name> in restic backups)
    # - settings (config files built from options, as an attrset of names to `formats` entries)
    mkOptions =
      args@{
        name,
        id,
        tags,
        ...
      }:
      {
        enable = mkEnableOption "Enable ${name}";
        user = {
          name = mkOption {
            type = types.str;
            default = name;
            description = "The user to create and use for ${name}.";
          };
          id = mkOption {
            type = types.int;
            default = id;
            description = "The uid/gid for the user.";
          };
        };
        tags = mkOption {
          type = types.attrsOf types.str;
          default = tags;
          description = "The image tags to use.";
        };
        autoStart = mkOption {
          type = types.bool;
          default = args.autoStart or true;
          description = "If app should be auto started. Only some support this.";
        };
        backup = mkOption {
          type = types.bool;
          default = args.backup or true;
          description = "If ${name}'s dataset should be included in restic backups.";
        };
        settings = mapAttrs (
          file: format:
          mkOption {
            inherit (format) type;
            default = { };
            description = "The contents of ${name}'s ${file} config file.";
          }
        ) (args.settings or { });
      };

    # Creates systemd service dependencies on other quadlets
    # - deps (list of quadlet refs, e.g. containers.foo.ref, which quadlet translates to services)
    mkDeps = deps: {
      Requires = deps;
      After = deps;
    };

    # Creates multiple sops-nix secrets
    # - keys (list of the keys to create secrets for)
    # - sopsFile (string containing the path to the secret file)
    mkSecrets =
      keys: sopsFile:
      builtins.listToAttrs (
        map (key: {
          name = key;
          value = {
            inherit key sopsFile;
          };
        }) keys
      );

    # Returns a list of all apps that should be running.
    # - config (config to check apps for)
    getApps =
      config:
      builtins.attrNames (
        filterAttrs (_: v: v.enable or false && v.autoStart or false) (with config; custom.apps or { })
      );

    # Returns a list of all service containers.
    # - config (config to check apps for)
    getServices =
      config:
      map (s: "${s}.service") (
        builtins.attrNames (
          with config; if virtualisation ? quadlet then virtualisation.quadlet.containers else { }
        )
      );
  };
}
