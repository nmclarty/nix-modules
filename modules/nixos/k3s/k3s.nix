{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (lib) optionals;
  isServer = config.services.k3s.role == "server";
  registries = (pkgs.formats.yaml { }).generate "registries.yaml" {
    mirrors."*" = { };
  };
in
{
  sops.secrets = {
    "k3s/token".sopsFile = config.custom.base.secrets.k3s;
    # k3s generates this on first start; pinning it lets a reinstalled node rejoin
    "k3s/node-password" = {
      sopsFile = config.custom.base.secrets.system;
      path = "/etc/rancher/node/password";
    };
  };

  custom.server = {
    # cluster data lives in PVCs and is backed up inside the cluster, not per host
    backup.enable = lib.mkDefault false;
    alloy.scrapes.etcd = lib.mkIf isServer { address = "127.0.0.1:2381"; };
  };

  networking.firewall.allowedTCPPorts = [
    5001 # embedded registry
    10250 # kubelet
  ]
  ++ optionals isServer [
    2379 # etcd client
    2380 # etcd peer
    6443 # apiserver
  ];

  services = {
    k3s = {
      enable = true;
      package = pkgs.k3s_1_36;
      tokenFile = config.sops.secrets."k3s/token".path;
      disable = optionals isServer [
        "local-storage"
        "traefik"
      ];
      gracefulNodeShutdown.enable = true;
      extraKubeletConfig = {
        failSwapOn = false;
        memorySwap.swapBehavior = "LimitedSwap";
      };
      extraFlags = [
        "--private-registry=${registries}"
      ]
      ++ optionals isServer [
        "--secrets-encryption"
        "--embedded-registry"
        # pods rejected during graceful node shutdown otherwise pile up until the default of 12500
        "--kube-controller-manager-arg=terminated-pod-gc-threshold=100"
      ];
    };
    # at least the shutdown grace period, or the kubelet writes its own logind override into /etc
    logind.settings.Login.InhibitDelayMaxSec =
      config.services.k3s.gracefulNodeShutdown.shutdownGracePeriod;
  };
}
