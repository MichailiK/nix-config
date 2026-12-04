{
  lib,
  config,
  ...
}: let
  inherit (lib) mkOption types;
in {
  # The default user to create with wheel permissions etc.
  options.mich.hive.defaultUser = {
    name = mkOption {type = types.str;};
    description = mkOption {
      type = types.nullOr types.str;
      default = null;
    };
    wheel = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to grant the default user the wheel group";
    };
    extraGroups = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Additional groups to add to the default user";
    };
    authorizedKeys = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "The authorized SSH keys for the default user.";
    };
    rootSshAccess = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to also authorize the default user's SSH keys for root, with
        agent, port and X11 forwarding disabled. Nodes have no sudo, so this
        is how root is reached remotely, including for deployments.
      '';
    };
    packages = mkOption {
      type = types.listOf types.package;
      default = [];
      description = "Packages to add to the default user";
    };
    hashedPassword = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        Path to file that has the default user's password.
        (mkpasswd to make one.)
      '';
    };
    hashedPasswordFile = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = ''
        Path to file that has the default user's password.
        (mkpasswd to make one.)
      '';
    };
  };

  config.users.users = lib.mkIf (config.mich.hive.defaultUser.name != null) (let
    inherit
      (config.mich.hive.defaultUser)
      name
      description
      wheel
      extraGroups
      authorizedKeys
      packages
      hashedPassword
      hashedPasswordFile
      ;
  in {
    ${name} = {
      inherit name description packages hashedPassword hashedPasswordFile;
      isNormalUser = true;
      extraGroups = lib.optionals wheel ["wheel"] ++ extraGroups;
      openssh.authorizedKeys.keys = authorizedKeys;
    };

    root.openssh.authorizedKeys.keys = lib.mkIf config.mich.hive.defaultUser.rootSshAccess (
      map (key: "no-agent-forwarding,no-port-forwarding,no-X11-forwarding ${key}") authorizedKeys
    );
  });

  # E.g. for SSH tunnels to local services
  config.mich.loopbackPolicy.adminUsers = lib.mkIf (config.mich.hive.defaultUser.name != null) [
    config.mich.hive.defaultUser.name
  ];
}
