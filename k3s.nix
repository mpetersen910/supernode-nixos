{ pkgs, ... }:

# Bench cluster: supernode is the k3s server and image registry, canpi joins
# as an agent over eno1. Workloads come from github.com/mpetersen910/can-gitops
# via Flux, which `flux bootstrap` installs into the cluster (not part of this
# config). The join token lives in /var/lib/rancher/k3s/server/node-token;
# never commit it here, this repo is public.

{
  services.k3s = {
    enable = true;
    role = "server";
    # canpi's agent is v1.36.2; a kubelet must not be newer than the API server
    package = pkgs.k3s_1_36;
    extraFlags = [
      # Without these k3s picks the default-route interface (Wi-Fi), which
      # canpi can't reach
      "--node-ip=192.168.50.1"
      "--advertise-address=192.168.50.1"
      "--flannel-iface=eno1"
      "--tls-san=supernode.bench"
      # Lets kubectl/flux run without sudo; it is the cluster admin credential
      "--write-kubeconfig-mode=0644"
    ];
  };

  # Plain-HTTP registry that gocanpi's build.sh pushes to and canpi pulls from
  # (canpi has no internet). Listens everywhere, but the firewall only opens
  # it on the bench interface.
  services.dockerRegistry = {
    enable = true;
    listenAddress = "0.0.0.0";
    port = 5000;
    enableDelete = true;
    enableGarbageCollect = true;
  };

  networking.firewall.interfaces.eno1 = {
    allowedTCPPorts = [
      5000  # registry
      6443  # Kubernetes API, for canpi's agent
      30300 # Grafana NodePort
    ];
    allowedUDPPorts = [ 8472 ]; # flannel VXLAN between the two nodes
  };
  # Pod traffic arrives on these after flannel decapsulates it
  networking.firewall.trustedInterfaces = [ "cni0" "flannel.1" ];

  # kubectl, crictl and ctr come with the k3s package
  environment.systemPackages = [ pkgs.fluxcd ];
  environment.variables.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
}
