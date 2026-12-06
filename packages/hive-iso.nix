{
  nixpkgs,
  inputs,
  ilib,
  pkgs,
  modules,
  iliPresets,
  graphical ? false,
  ...
}: let
  hostSystem = pkgs.stdenv.hostPlatform.system;
in
  (nixpkgs.lib.nixosSystem {
    specialArgs = {
      inherit inputs ilib;
      nodes = {};
    };
    modules =
      [
        ({
          config,
          modulesPath,
          lib,
          pkgs,
          iliPkgs,
          ...
        }: {
          users.users.${config.mich.hive.defaultUser.name}.hashedPassword = lib.mkForce "";
          security.pam.services.polkit-1.allowNullPassword = true;

          nixpkgs.hostPlatform = hostSystem;
          imports =
            if graphical
            then ["${modulesPath}/installer/cd-dvd/installation-cd-graphical-base.nix"]
            else ["${modulesPath}/installer/cd-dvd/installation-cd-minimal-new-kernel-no-zfs.nix"];
          isoImage.squashfsCompression = "zstd -Xcompression-level 6";
          networking.useDHCP = lib.mkForce true;
          environment.systemPackages = [
            pkgs.gnupg
            iliPkgs.sq-softkeys
            pkgs.libfido2
            pkgs.openpgp-card-tools
          ];
        })
        ({
          lib,
          pkgs,
          ...
        }:
          lib.mkIf graphical {
            boot.kernelPackages = pkgs.linuxPackages_latest;
            boot.supportedFilesystems.zfs = lib.mkForce false;
            isoImage.edition = "plasma";
          })
      ]
      ++ (builtins.attrValues modules)
      ++ (builtins.attrValues ({
          inherit
            (iliPresets.hive)
            base
            yubikey
            ;
          inherit
            (iliPresets)
            nix
            openssh
            ;
        }
        // nixpkgs.lib.optionalAttrs graphical {
          inherit (iliPresets.desktop) kde;
        }));
  }).config.system.build.isoImage
