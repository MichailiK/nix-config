{...}: {
  security.sudo.wheelNeedsPassword = false;

  virtualisation = {
    containers.enable = true;
    podman = {
      enable = true;
      dockerCompat = true;
      defaultNetwork.settings.dns_enabled = true;
    };
  };

  systemd.network = {
    # view in `networkctl status <interface>`
    config.networkConfig.SpeedMeter = true;
  };
}
