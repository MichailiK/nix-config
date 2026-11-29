{
  lib,
  modulesPath,
  ...
}: {
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
  ];

  boot.initrd.availableKernelModules = [
    "ahci"
    "xhci_pci"
    "virtio_pci"
    "virtio_scsi"
    "virtio_blk"
    "sr_mod"
  ];
  boot.initrd.kernelModules = [];
  boot.kernelModules = [];
  boot.extraModulePackages = [];

  # Layout:
  # - (Ceph-backed) NVMe /dev/vda (GPT):
  #   - vda1 - 1M BIOS boot partition (GRUB)
  #   - vda2 "boot" - 1G vfat ESP: /boot
  #   - vda3 "cryptroot" - LUKS2 (see ./fde.nix)
  #     - btrfs: @root, @nix, @home, @swap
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
    "/swap" = subvol "@swap" {compress = false;};

    "/boot" = {
      device = "/dev/disk/by-partlabel/boot";
      fsType = "vfat";
      options = ["fmask=0077" "dmask=0077"];
    };
  };

  swapDevices = [
    {
      device = "/swap/swapfile";
      size = 4 * 1024;
    }
  ];

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
}
