{
  inputs,
  nixpkgs,
  lib,
  ...
}: let
  wire = inputs.wire;
in {
  constructNode = builtins.throw "The wire deployment tool does not support constructing singular nodes";

  constructHive = nodes:
    wire.makeHive (
      {
        meta = {
          # TODO figure out a nicer way around this
          nixpkgs = import nixpkgs {
            system = "x86_64-linux";
            overlays = [];
          };

          # Use the nixpkgs the node has provided in its meta.nix
          nodeNixpkgs = lib.pipe nodes [
            (lib.filterAttrs (name: value: value.nixpkgs != null))
            (builtins.mapAttrs (name: value: import value.nixpkgs {system = "x86_64-linux";}))
          ];

          # Add any specialArgs the node has provided in its meta.nix
          nodeSpecialArgs = lib.pipe nodes [
            (lib.filterAttrs (name: value: value.specialArgs != null))
            (builtins.mapAttrs (name: value: value.specialArgs))
          ];
        };

        defaults = {
          name,
          config,
          lib,
          pkgs,
          options,
          ...
        }: {
          # wire deployment specific configuration
          config.deployment = let
            hasHive = lib.hasAttrByPath ["mich" "hive"] options;
            asRoot = hasHive && config.mich.hive.defaultUser.rootSshAccess;
          in {
            # Nodes have no sudo, so deploy over SSH as root without elevating.
            # This includes the local node, as local deployments would elevate
            # with privilegeEscalationCommand.
            allowLocalDeployment = lib.mkDefault (!asRoot);
            privilegeEscalationCommand = lib.mkIf asRoot (lib.mkDefault []);
            #buildOnTarget = lib.mkDefault true;
            target = lib.mkIf hasHive {
              host = let
                sshConfig = config.mich.hive.ssh;
              in
                lib.mkDefault (
                  if (!sshConfig.enable)
                  then null
                  else sshConfig.host
                );
              user = lib.mkDefault (
                if asRoot
                then "root"
                else config.mich.hive.defaultUser.name
              );
            };
          };
        };
      }
      // (
        # Add all nodes into this attrset for wire to recognize
        builtins.mapAttrs (name: node: {
          imports = node.modulesForTool "wire";
        })
        nodes
      )
    );
}
