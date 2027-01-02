{ lib, config, ... }:
let
  inherit (lib) mkIf optionals recursiveUpdate;
  isServer = config.services.k3s.role == "server";
  # cilium's default 10.0.0.0/8 overlaps the LAN
  podCIDR = "10.42.0.0/16";
in
{
  networking.firewall = {
    # cilium drops packets under strict rp_filter
    checkReversePath = "loose";
    allowedTCPPorts = [
      4240 # cilium health
      4244 # hubble
    ];
    allowedUDPPorts = [
      51871 # cilium wireguard
    ];
  };

  # networkd would otherwise remove the routes and rules Cilium adds when it restarts
  systemd.network.config.networkConfig = {
    ManageForeignRoutes = false;
    ManageForeignRoutingPolicyRules = false;
  };

  services.k3s = {
    disable = optionals isServer [ "servicelb" ];
    extraFlags = optionals isServer [
      "--flannel-backend=none"
      "--disable-network-policy"
      "--disable-kube-proxy"
    ];
    autoDeployCharts = mkIf isServer {
      cilium = {
        name = "cilium";
        repo = "https://helm.cilium.io";
        version = "1.20.6";
        hash = "sha256-9wOQctxbeOA4qmMn3rN/bnT5oKZZuaIRPpYWqrdQ1Go=";
        targetNamespace = "kube-system";
        # install on hostNetwork before a CNI exists
        extraFieldDefinitions.spec.bootstrap = true;
        values = recursiveUpdate {
          kubeProxyReplacement = true;
          # tailscale l4 proxies forward via nftables dnat, bypassing socket-level lb
          socketLB.hostNamespaceOnly = true;
          # 6444 works on both servers (apiserver) and agents (local LB)
          k8sServiceHost = "127.0.0.1";
          k8sServicePort = 6444;
          inherit (config.custom.k3s.cilium) devices;
          ipam.operator.clusterPoolIPv4PodCIDRList = [ podCIDR ];
          routingMode = "native";
          ipv4NativeRoutingCIDR = podCIDR;
          # needs every node on the same L2 segment
          autoDirectNodeRoutes = true;
          encryption = {
            enabled = true;
            type = "wireguard";
          };
          l2announcements.enabled = true;
          rollOutCiliumPods = true;
          operator.rollOutPods = true;
        } config.custom.k3s.cilium.values;
      };
    };
  };
}
