{config, ...}: {
  boot.loader.grub = {
    enable = true;
    device = "/dev/vda";
    efiSupport = true;
    efiInstallAsRemovable = true;
    configurationLimit = 10;
  };

  boot.initrd = {
    availableKernelModules = ["virtio_net"];

    luks.devices.cryptroot = {
      device = "/dev/disk/by-partlabel/cryptroot";
      allowDiscards = true;
      bypassWorkqueues = true;
    };

    network = {
      enable = true;
      ssh = {
        enable = true;
        port = 22;
        hostKeys = [
          "/etc/secrets/initrd/ssh_host_mldsa44_ed25519_key"
          "/etc/secrets/initrd/ssh_host_ed25519_key"
        ];
        authorizedKeys = config.mich.hive.defaultUser.authorizedKeys;
      };
    };
  };
}
