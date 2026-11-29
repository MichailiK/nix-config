{
  lib,
  modulesPath,
  ...
}: {
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
  ];

  boot.initrd.availableKernelModules = ["xhci_pci" "usbhid" "usb_storage" "uas" "sd_mod"];
  boot.initrd.kernelModules = [];
  boot.kernelModules = [];
  boot.extraModulePackages = [];

  # Layout:
  # - SD card (MBR):
  #   - mmcblk0p1 "PIBOOT" - FAT32 (vol id B007-5D01): firmware, U-Boot, extlinux, kernels, rescue (see ./boot.nix)
  # - SSD (GPT):
  #   - sda1 "pi-xfslog" - 2G: external XFS log for /storage/hdd1 (PARTUUID kept from the old layout)
  #   - sda2 "pi-swap" - 2G swap, encrypted with a random key on every boot
  #   - sda3 "pi-cryptroot" - LUKS2, Adiantum since the Pi 4 has no AES instructions (see ./boot.nix)
  #     - btrfs (55e04306-…): @root, @nix, @home
  # - HDD:
  #   - part 1 - XFS (872d147c-…): /storage/hdd1
  #   - part 2 - btrfs (427fd883-…): /storage/hdd1b
  fileSystems = let
    subvol = name: {
      compress ? true,
      noatime ? true,
      options ? [],
    }: {
      device = "/dev/mapper/cryptroot";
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
    "/home" = subvol "@home" {};

    "/boot" = {
      device = "/dev/disk/by-uuid/B007-5D01";
      fsType = "vfat";
      # nofail: a missing/broken SD card shouldn't prevent the system from booting
      options = ["nofail" "noatime" "fmask=0022" "dmask=0022"];
    };

    "/storage/hdd1" = {
      device = "/dev/disk/by-uuid/872d147c-c0fe-44f4-b06d-81a3d8cb4273";
      fsType = "xfs";
      options = [
        "logdev=/dev/disk/by-partuuid/19f8d5f7-9efc-45e4-ab94-cc623b97245b" # sda1 "pi-xfslog"
        "noatime"
        "nofail"
      ];
    };
    "/storage/hdd1b" = {
      device = "/dev/disk/by-uuid/427fd883-d6ba-4990-a58e-4c44ef835bb4";
      fsType = "btrfs";
      options = ["noatime" "nofail"];
    };
  };

  swapDevices = [
    {
      device = "/dev/disk/by-partlabel/pi-swap";
      options = ["nofail"];
      randomEncryption = {
        enable = true;
        cipher = "xchacha12,aes-adiantum-plain64";
        keySize = 256;
        allowDiscards = true;
      };
    }
  ];

  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
}
