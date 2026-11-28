{
  pkgs,
  lib,
  config,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.ssh;

  # Non-empty string without whitespace, e.g. a host name or host pattern
  word = types.strMatching "[^[:space:]]+";

  hostOpts = {name, ...}: {
    options = {
      host = mkOption {
        type = types.nonEmptyListOf word;
        description = ''
          The host pattern(s) that should be used to identify this system.
          Equivalent to ssh_config(5) Host keyword.
          Defaults to the attribute name.
        '';
        default = [name];
        example = [
          "example"
          "example.com"
          "example.tail1234.ts.net"
        ];
      };
      hostName = mkOption {
        type = types.nullOr word;
        description = ''
          Specifies the real host name to log into.
          Equivalent to ssh_config(5) Hostname option.
          Generally, you should not set this option, unless there is only
          one hostname you would want to connect to this system through.
        '';
        default = null;
      };
      publicKeys = mkOption {
        type = types.listOf types.str;
        description = ''
          The expected SSH public keys for this host.
          Use `ssh-keyscan` to obtain the public keys of a server.
          Remove the host name from the output of `ssh-keyscan`.
        '';
        default = [];
        example = [
          "ssh-ed25519 AAAAC3Nza...22Ir8R"
          "ssh-rsa AAAAB3Nza...fzeRw=="
        ];
      };
      extraConfig = mkOption {
        type = types.attrsOf (types.either types.str types.bool);
        description = ''
          Extra options for this host's `Host` block in `ssh_config`.
          Booleans translate to "yes"/"no".
          See ssh_config(5) manpage for options.
        '';
        default = {};
        example = lib.literalExpression ''
          {
            IdentityFile = "%d/.ssh/example_id_rsa";
            ForwardAgent = true; # translates to "yes"
            PasswordAuthentication = false; # translates to "no"
          }
        '';
      };
    };
  };

  # The name ssh looks up (and stores) a host's keys under in known_hosts:
  # HostKeyAlias if set, otherwise the real host name or the host patterns.
  knownHostsName = host:
    host.extraConfig.HostKeyAlias or (
      if host.hostName != null
      then host.hostName
      else lib.concatStringsSep "," host.host
    );

  hostsWithKeys = lib.filterAttrs (_: host: host.publicKeys != []) cfg.hosts;
  hostsWithOptions = lib.filterAttrs (_: host: host.hostName != null || host.extraConfig != {}) cfg.hosts;

  knownHostsFile = pkgs.writeText "mich_ssh_known_hosts" (lib.concatLines (
    ["# Automatically generated ssh_known_hosts file using mich.ssh.hosts.<name>"]
    ++ lib.concatLists (lib.mapAttrsToList (
        name: host:
          ["" "# ${name}"]
          ++ map (key: "${knownHostsName host} ${key}") host.publicKeys
      )
      hostsWithKeys)
  ));

  sshConfigFile = pkgs.writeText "mich_ssh_config" (lib.concatLines (
    ["# Automatically generated ssh_config file using mich.ssh.hosts.<name>"]
    ++ lib.concatLists (lib.mapAttrsToList (
        name: host:
          [
            ""
            "# ${name}"
            "Host ${lib.concatStringsSep " " (host.host ++ lib.optional (host.hostName != null) host.hostName)}"
          ]
          ++ lib.optional (host.hostName != null) "\tHostname ${host.hostName}"
          ++ lib.mapAttrsToList (
            option: value: "\t${option} ${
              if lib.isBool value
              then lib.boolToYesNo value
              else value
            }"
          )
          host.extraConfig
      )
      hostsWithOptions)
  ));
in {
  options.mich.ssh.hosts = mkOption {
    type = types.attrsOf (types.submodule hostOpts);
    default = {};
    description = ''
      SSH hosts to add to the system-wide ssh_config and ssh_known_hosts.
    '';
  };

  config.programs.ssh = {
    knownHostsFiles = lib.mkIf (hostsWithKeys != {}) [knownHostsFile];
    extraConfig = lib.mkIf (hostsWithOptions != {}) "Include ${sshConfigFile}";
  };
}
