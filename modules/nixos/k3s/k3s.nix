{
  lib,
  pkgs,
  config,
  ...
}:
let
  inherit (lib) optionals;
  isServer = config.services.k3s.role == "server";
  secrets = config.custom.base.secrets;
in
{
  sops.secrets = {
    # agents hold the agent token, which can't join control-plane nodes
    "k3s/token".sopsFile = if isServer then secrets.k3s else secrets.system;
    "k3s/agent_token" = lib.mkIf isServer { sopsFile = secrets.k3s; };
    # k3s generates this on first start; pinning it lets a reinstalled node rejoin
    "k3s/node_password" = {
      sopsFile = secrets.system;
      path = "/etc/rancher/node/password";
    };
  };

  custom.server = {
    # cluster data lives in PVCs and is backed up inside the cluster, not per host
    backup.enable = lib.mkDefault false;
    alloy.scrapes.etcd = lib.mkIf isServer { address = "127.0.0.1:2381"; };
  };

  networking.firewall.allowedTCPPorts = [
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
      agentTokenFile = lib.mkIf isServer config.sops.secrets."k3s/agent_token".path;
      disable = optionals isServer [
        "local-storage"
        "traefik"
      ];
      gracefulNodeShutdown.enable = true;
      extraKubeletConfig = {
        failSwapOn = false;
        # only counts while the kubelet stays up, so longer ages rarely trigger between restarts
        imageMaximumGCAge = "24h";
        memorySwap.swapBehavior = "LimitedSwap";
      };
      extraFlags = optionals isServer [
        "--secrets-encryption"
        # pods rejected during graceful node shutdown otherwise pile up until the default of 12500
        "--kube-controller-manager-arg=terminated-pod-gc-threshold=100"
        # single-replica pods otherwise wait 5 minutes on a dead node before moving
        "--kube-apiserver-arg=default-not-ready-toleration-seconds=30"
        "--kube-apiserver-arg=default-unreachable-toleration-seconds=30"
      ];
    };
    # at least the shutdown grace period, or the kubelet writes its own logind override into /etc
    logind.settings.Login.InhibitDelayMaxSec =
      config.services.k3s.gracefulNodeShutdown.shutdownGracePeriod;
    helper-tools.deploy.settings = lib.mkIf isServer (
      let
        nodeReady = [
          (lib.getExe' config.services.k3s.package "k3s")
          "kubectl"
          "wait"
          "--for=condition=Ready"
          "node/${config.networking.hostName}"
          "--timeout=60s"
        ];
      in
      {
        # etcd loses quorum if control-plane nodes restart together
        lock = {
          group = "k3s";
          ready_command = nodeReady;
        };
        health_command = nodeReady;
      }
    );
  };
}
