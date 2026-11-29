{...}: {
  systemd.network = {
    # view in `networkctl status <interface>`
    config.networkConfig.SpeedMeter = true;
  };
}
