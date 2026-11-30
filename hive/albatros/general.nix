{...}: {
  networking.nftables.enable = true;

  systemd.network = {
    # view in `networkctl status <interface>`
    config.networkConfig.SpeedMeter = true;
  };
}
