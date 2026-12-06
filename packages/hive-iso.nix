{
  nixpkgs,
  inputs,
  ilib,
  pkgs,
  modules,
  iliPresets,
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
          imports = ["${modulesPath}/installer/cd-dvd/installation-cd-minimal-new-kernel-no-zfs.nix"];
          isoImage.squashfsCompression = "zstd -Xcompression-level 6";
          networking.useDHCP = lib.mkForce true;
          environment.systemPackages = [
            pkgs.gnupg
            iliPkgs.sq-softkeys
            pkgs.libfido2
            pkgs.openpgp-card-tools
          ];
        })
      ]
      ++ (builtins.attrValues modules)
      ++ (builtins.attrValues {
        inherit
          (iliPresets.desktop)
          kde
          ;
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
      });
  }).config.system.build.isoImage
