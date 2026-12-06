{
  config,
  lib,
  pkgs,
  modulesPath,
  ...
}: {
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = ["xhci_pci" "ahci" "nvme" "usbhid" "usb_storage" "sd_mod"];
  boot.initrd.kernelModules = [];
  boot.kernelModules = ["kvm-intel"];
  boot.extraModulePackages = [];

  # Layout:
  # - NVMe SSD, nvme0n1 (GPT):
  #   - nvme0n1p1 - 8G vfat ESP (06A8-047B): /boot (systemd-boot)
  #   - nvme0n1p2 - 1.8T btrfs (0bfc86cc-…): @root, @nix, @home
  #   - nvme0n1p4 - 32G swap (02a2b473-…)
  fileSystems = let
    subvol = name: {
      compress ? true,
      noatime ? true,
      options ? [],
    }: {
      device = "/dev/disk/by-uuid/0bfc86cc-6614-47f2-ac9d-e3ef6eab5601";
      fsType = "btrfs";
      options =
        ["subvol=${name}"]
        ++ lib.optional compress "compress=zstd"
        ++ lib.optional noatime "noatime"
        ++ options;
    };
  in {
    "/" = subvol "@root" {};
    "/nix" = subvol "@nix" {};
    "/home" = subvol "@home" {noatime = false;};

    "/boot" = {
      device = "/dev/disk/by-uuid/06A8-047B";
      fsType = "vfat";
      options = ["fmask=0077" "dmask=0077"];
    };
  };

  swapDevices = [
    {
      device = "/dev/disk/by-partuuid/6b1bd99b-4e79-4636-aa85-418432ca7439";
      randomEncryption.enable = true;
    }
  ];

  # Enables DHCP on each ethernet and wireless interface. In case of scripted networking
  # (the default) this is the recommended approach. When using systemd-networkd it's
  # still possible to use this option, but it's recommended to use it in conjunction
  # with explicit per-interface declarations with `networking.interfaces.<interface>.useDHCP`.
  networking.useDHCP = lib.mkDefault true;
  # networking.interfaces.enp3s0.useDHCP = lib.mkDefault true;
  # networking.interfaces.wlp4s0.useDHCP = lib.mkDefault true;

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
}
