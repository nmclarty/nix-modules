{ lib, config, ... }:
let
  inherit (lib) optionals;
  isServer = config.services.k3s.role == "server";
in
{
  sops.secrets."k3s/token".sopsFile = config.custom.base.secrets.k3s;

  networking.firewall.allowedTCPPorts = [
    10250 # kubelet
  ]
  ++ optionals isServer [
    2379 # etcd client
    2380 # etcd peer
    6443 # apiserver
  ];

  services.k3s = {
    enable = true;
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
    extraFlags = optionals isServer [ "--secrets-encryption" ];
  };
}
