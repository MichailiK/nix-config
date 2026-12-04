# Boot setup: SD card holds only the boot partition; root lives on the USB SSD.
#
# SD card (MBR, single partition with the bootable flag, so U-Boot only scans it):
# - mmcblk0p1  FAT32 "PIBOOT", vol id B007-5D01, mounted at /boot
#   - Raspberry Pi firmware, config.txt, armstub, U-Boot: copied once by hand,
#     firmware updates are manual.
#   - extlinux/extlinux.conf + nixos/: managed by the generic-extlinux builder
#   - rescue/: RAM-only rescue system (see below)
#
# Recovery paths, no display required:
# - stage 1 can't mount root  -> initrd shell: `ssh -o RemoteCommand=none unlock.michaili-pi`
# - booted system is broken   -> `pi-reboot-rescue` as root beforehand, or edit
#   DEFAULT in extlinux/extlinux.conf on the FAT partition from any machine
# - SD card is broken         -> re-create it (FAT partition + firmware + config)
{
  config,
  lib,
  pkgs,
  inputs,
  modulesPath,
  ...
}: let
  bootVolumeId = "B007-5D01";
  extlinuxCfg = config.boot.loader.generic-extlinux-compatible;
  mainPkgs = pkgs;
  cfg = config.mich.pi;

  # Placeholder so this config can build on its own
  exampleInitrdHostKey = "${(import (pkgs.path + "/nixos/tests/ssh-keys.nix") pkgs).snakeOilEd25519PrivateKey}";

  initrdHostKeys =
    {"/etc/ssh/ssh_host_ed25519_key" = cfg.initrdSshHostKey;}
    // lib.optionalAttrs (cfg.initrdSshMldsaHostKey != null) {
      "/etc/ssh/ssh_host_mldsa44_ed25519_key" = cfg.initrdSshMldsaHostKey;
    };
  initrdHostKeyPaths = builtins.attrNames initrdHostKeys;

  # Minimal NixOS running entirely from RAM.
  # Boots in case the USB controller or SSD fails.
  rescue =
    (import (pkgs.path + "/nixos/lib/eval-config.nix") {
      system = null;
      modules = [
        # Only netboot modules, as the installer modules include a nixpkgs channel,
        # python, NetworkManager, which can be multiple GiB uncompressed
        (modulesPath + "/installer/netboot/netboot.nix")
        (modulesPath + "/profiles/minimal.nix")
        (modulesPath + "/profiles/perlless.nix")
        inputs.nixos-hardware.nixosModules.raspberry-pi-4
        ({
          lib,
          pkgs,
          ...
        }: {
          nixpkgs.pkgs = lib.mkForce mainPkgs;
          system.stateVersion = config.system.stateVersion;

          # Same kernel as the main system: shared build/cache & device trees,
          # same USB quirks.
          boot.kernelPackages = config.boot.kernelPackages;
          boot.kernelParams = lib.filter (lib.hasPrefix "usb") config.boot.kernelParams;
          boot.supportedFilesystems.zfs = lib.mkForce false;
          boot.loader.grub.enable = false;
          boot.loader.generic-extlinux-compatible.enable = lib.mkForce false;

          # Keep the RAM footprint small: no nixos-rebuild & co., and use
          # userborn instead of the perl-based user setup.
          system.disableInstallerTools = true;
          services.userborn.enable = true;

          networking.hostName = "michaili-pi-rescue";
          networking.useNetworkd = true;
          systemd.network.networks."10-ethernet" = {
            matchConfig.Type = "ether";
            networkConfig.DHCP = "yes";
            dhcpV4Config.ClientIdentifier = "mac";
          };

          services.openssh.enable = true;
          users.users.root.openssh.authorizedKeys.keys = config.mich.hive.defaultUser.authorizedKeys;

          environment.systemPackages = builtins.attrValues {
            inherit
              (pkgs)
              btrfs-progs
              cryptsetup
              dosfstools
              gptfdisk
              parted
              smartmontools
              rsync
              usbutils
              pciutils
              ;
          };

          # Point extlinux back at the normal system after the rescue system has booted.
          systemd.services.rescue-reset-boot-default = {
            description = "Reset extlinux DEFAULT back to the normal system";
            wantedBy = ["multi-user.target"];
            requires = ["dev-disk-by\\x2duuid-B007\\x2d5D01.device"];
            after = ["dev-disk-by\\x2duuid-B007\\x2d5D01.device"];
            serviceConfig.Type = "oneshot";
            path = [pkgs.util-linux pkgs.gnused];
            script = ''
              mkdir -p /run/piboot
              mount /dev/disk/by-uuid/${bootVolumeId} /run/piboot
              sed -i 's/^DEFAULT rescue$/DEFAULT nixos-default/' /run/piboot/extlinux/extlinux.conf
              umount /run/piboot
            '';
          };
        })
      ];
    }).config;

  rescueFiles = pkgs.linkFarm "michaili-pi-rescue-boot" {
    "Image" = "${rescue.system.build.kernel}/${rescue.system.boot.loader.kernelFile}";
    "initrd" = "${rescue.system.build.netbootRamdisk}/initrd";
    "dtbs" = rescue.hardware.deviceTree.package;
  };

  rescueEntry = ''

    LABEL rescue
      MENU LABEL Rescue system (RAM)
      LINUX ../rescue/Image
      INITRD ../rescue/initrd
      APPEND init=${rescue.system.build.toplevel}/init ${toString rescue.boot.kernelParams}
      FDTDIR ../rescue/dtbs
  '';

  # Stock generic-extlinux install, plus the rescue files & entry.
  installBootLoader = pkgs.writeShellScript "install-extlinux-with-rescue" ''
    set -euo pipefail
    if ! ${pkgs.util-linux}/bin/mountpoint -q /boot; then
      echo "error: /boot (SD card) is not mounted, refusing to install the bootloader" >&2
      exit 1
    fi

    ${extlinuxCfg.populateCmd} -d /boot -c "$@"

    if [ "$(cat /boot/rescue/.source 2>/dev/null || true)" != "${rescueFiles}" ]; then
      echo "updating rescue system on /boot..." >&2
      rm -rf /boot/rescue.tmp
      mkdir /boot/rescue.tmp
      cp -rL ${rescueFiles}/. /boot/rescue.tmp/
      echo "${rescueFiles}" > /boot/rescue.tmp/.source
      rm -rf /boot/rescue
      mv /boot/rescue.tmp /boot/rescue
    fi

    cat >> /boot/extlinux/extlinux.conf <<'EOF'
    ${rescueEntry}
    EOF
    sync
  '';
in {
  options.mich.pi.initrdSshHostKey = lib.mkOption {
    type = lib.types.path;
    default = exampleInitrdHostKey;
    description = ''
      Private ed25519 host key for the initrd's sshd (LUKS unlock and rescue shell).
      The extlinux bootloader can't inject initrd secrets, so this key ends up
      in the Nix store & on the unencrypted SD card, hence it MUST ONLY be used
      for the initrd. Defaults to nixpkgs' "snakeoil" test key, which must never
      be trusted.
    '';
  };

  options.mich.pi.initrdSshMldsaHostKey = lib.mkOption {
    type = lib.types.nullOr lib.types.path;
    default = null;
    description = ''
      Private mldsa44-ed25519 (post-quantum) host key for the initrd's sshd, in
      addition to `mich.pi.initrdSshHostKey` and with the same caveats.
      The initrd's sshd doesn't offer a post-quantum host key if this is unset.
    '';
  };

  config = {
    warnings = lib.optional (toString cfg.initrdSshHostKey == exampleInitrdHostKey) ''
      michaili-pi: the initrd SSH server uses the PUBLIC nixpkgs "snakeoil" test
      host key (mich.pi.initrdSshHostKey is unset).
      DO NOT trust the snekaoil test host key.
    '';

    boot.loader.generic-extlinux-compatible.configurationLimit = 10;
    system.build.installBootLoader = lib.mkForce installBootLoader;

    environment.systemPackages = [
      (pkgs.writeShellScriptBin "pi-reboot-rescue" ''
        set -euo pipefail
        conf=/boot/extlinux/extlinux.conf
        grep -q '^LABEL rescue$' "$conf" || { echo "no rescue entry in $conf" >&2; exit 1; }
        sed -i 's/^DEFAULT .*/DEFAULT rescue/' "$conf"
        sync
        echo "Rebooting to rescue system..."
        systemctl reboot
      '')
    ];

    boot.initrd.availableKernelModules = [
      "dm_crypt"
      # Crypto (RPi 4B has no AES instructions, so Adiantum + XChaCha12 is used)
      "adiantum"
      "chacha"
      # Ethernet
      "genet"
      "mdio_bcm_unimac"
      "broadcom"
      "bcm_phy_lib"
      # to fix up boot partitions from an initrd shell
      "ext4"
      "vfat"
      "nls_cp437" # extended ASCII
      "nls_iso8859_1" # Latin-1
    ];
    boot.initrd.luks.devices.cryptroot = {
      device = "/dev/disk/by-partlabel/pi-cryptroot";
      allowDiscards = true;
      bypassWorkqueues = true;
    };
    # root keeps a real shell in the initrd so it doubles as a rescue shell
    # (e.g. to fix extlinux.conf on the SD card): `ssh unlock.michaili-pi`
    # runs the passphrase prompt (the hive's default RemoteCommand), and
    # `ssh -o RemoteCommand=none unlock.michaili-pi` gives a shell.
    boot.initrd.systemd.extraBin = {
      sed = lib.getExe pkgs.gnused;
      grep = lib.getExe pkgs.gnugrep;
    };

    boot.initrd.network = {
      enable = true;
      ssh = {
        enable = true;
        port = 22;
        # hostKeys can't take a store path built by a derivation. the keys are
        # placed out-of-band below.
        ignoreEmptyHostKeys = true;
        extraConfig = lib.concatMapStrings (path: "HostKey ${path}\n") initrdHostKeyPaths;
        authorizedKeys = config.mich.hive.defaultUser.authorizedKeys;
      };
    };
    boot.initrd.systemd.contents = lib.mapAttrs (_: key: {source = key;}) initrdHostKeys;
    boot.initrd.systemd.services.sshd.preStart =
      lib.concatMapStrings (path: "/bin/chmod 0600 ${path}\n") initrdHostKeyPaths;

    boot.initrd.systemd.network.networks."10-ethernet" = {
      matchConfig.Type = "ether";
      networkConfig.DHCP = "yes";
      # The initrd has no machine-id (so a different DUID); identify by MAC in
      # both stages so the router hands out the same lease & name.
      dhcpV4Config.ClientIdentifier = "mac";
    };
    systemd.network.networks."99-ethernet-default-dhcp".dhcpV4Config.ClientIdentifier = "mac";

    # the `unlock.michaili-pi` hostname won't resolve on LAN, so point them at
    # the Pi's regular name.
    mich.hive.ssh.initrd.extraConfig.HostName = "michaili-pi";
  };
}
