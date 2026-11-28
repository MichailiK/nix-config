# Static network configuration, shared between the booted system and the
# initrd (for remote unlocking via SSH, see ./fde.nix).
{...}: let
  uplink = {
    matchConfig.MACAddress = "02:50:24:00:02:0c";
    address = [
      "176.116.18.151/24"
      "2a04:e8c0:18:820b::1/64"
    ];
    routes = [
      {Gateway = "176.116.18.1";}
      {Gateway = "fe80::1";} # on-link
    ];
    networkConfig.IPv6AcceptRA = false;
  };
in {
  networking.useDHCP = false;
  systemd.network.networks."10-uplink" =
    uplink
    // {
      cakeConfig = {
        Bandwidth = "2G";
        FlowIsolationMode = "dual-src-host"; # fairness is applied over source IPs first, then flows within them.
      };
    };
  boot.initrd.systemd.network.networks."10-uplink" = uplink;
}
