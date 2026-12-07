{
  inputs = {
    nixpkgs-nixos-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable-latest.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nixpkgs-unstable-small.url = "github:NixOS/nixpkgs/nixos-unstable-small";
    nixos-hardware.url = "github:NixOS/nixos-hardware";
    nix-caddy-withplugins.url = "github:MichailiK/nix-caddy-withplugins/nixos-unstable";
    wire.url = "github:forallsys/wire/trunk";
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs-nixos-unstable";
    };
  };
  outputs = {self, ...} @ inputs: let
    # The default/de-facto nixpkgs for this flake
    nixpkgs = inputs.nixpkgs-nixos-unstable;
    lib = nixpkgs.lib;

    # Each part of this flake gets passed all the others (like ilib/default.nix)
    args = lib.fix (self: {
      inherit inputs nixpkgs lib;
      ilib = import ./ilib self;
      modules = import ./modules self;
      iliPresets = import ./presets self;
      iliPackages' = import ./packages self;
    });
    inherit (args) ilib modules iliPackages';

    hive = ilib.hive.mkHive {
      nodeArgs = {
        defaultNixpkgs = nixpkgs;
        metaArgs = args;
        specialArgs = args;
        modules = builtins.attrValues modules;
      };
      directory = ./hive;
      predicate = name: !(lib.hasSuffix ".disabled" name);
    };
  in {
    formatter = ilib.forAllSystems (pkgs: pkgs.alejandra);
    devShells = ilib.forAllSystems (pkgs: {
      default = pkgs.mkShell {
        packages = builtins.attrValues {
          inherit
            (pkgs)
            alejandra
            nixd
            ;
          inherit (inputs.wire.packages.${pkgs.stdenv.hostPlatform.system}) wire;
        };
      };
    });
    nixosModules = modules;
    packages = ilib.forAllSystems (pkgs: iliPackages' pkgs);
    lib = ilib;

    # Hive-related attributes
    hive = hive;
    wire = ilib.hive.wire.constructHive hive;
    nixosConfigurations = ilib.hive.nixosConfigurations.constructHive hive;
  };
}
