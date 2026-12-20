{ lib, config, ... }:
let
  inherit (lib) mkIf;
  cfg = config.custom.k3s.flux;
  secretsFile = config.custom.base.secrets.k3s;
in
{
  config = mkIf (config.services.k3s.role == "server" && cfg.url != null) {
    sops = {
      secrets = {
        "flux/token".sopsFile = secretsFile;
        "flux/age_key".sopsFile = secretsFile;
      };
      templates."k3s/flux-secrets.yaml" = {
        path = "/var/lib/rancher/k3s/server/manifests/flux-secrets.yaml";
        content = ''
          apiVersion: v1
          kind: Namespace
          metadata:
            name: flux-system
          ---
          apiVersion: v1
          kind: Secret
          metadata:
            name: flux-git-auth
            namespace: flux-system
          stringData:
            username: git
            password: ${config.sops.placeholder."flux/token"}
          ---
          apiVersion: v1
          kind: Secret
          metadata:
            name: sops-age
            namespace: flux-system
          stringData:
            age.agekey: ${config.sops.placeholder."flux/age_key"}
        '';
      };
    };

    services.k3s = {
      autoDeployCharts.flux-operator = {
        repo = "oci://ghcr.io/controlplaneio-fluxcd/charts/flux-operator";
        version = "0.65.0";
        hash = "sha256-Dmlvg8mySgua+NYjBjtDE6JE7dFxe9wzGDkv/LqKydA=";
        targetNamespace = "flux-system";
        createNamespace = true;
      };

      # separate manifest so the CRD installs before k3s applies this
      manifests.flux-instance.content = {
        apiVersion = "fluxcd.controlplane.io/v1";
        kind = "FluxInstance";
        metadata = {
          name = "flux";
          namespace = "flux-system";
        };
        spec = {
          distribution = {
            version = "2.x";
            registry = "ghcr.io/fluxcd";
          };
          sync = {
            kind = "GitRepository";
            inherit (cfg) url ref path;
            pullSecret = "flux-git-auth";
          };
        };
      };
    };
  };
}
