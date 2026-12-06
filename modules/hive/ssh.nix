{
  lib,
  config,
  options,
  nodes ? {},
  ...
}: let
  inherit (lib) mkOption mkEnableOption types;
  cfg = config.mich.hive.ssh;
  # Options of a `mich.ssh.hosts.<name>` entry
  hostOpts = options.mich.ssh.hosts.type.getSubOptions [];
in {
  # This module depends on the default SSH module
  imports = [../default/ssh.nix];

  options.mich.hive.ssh = {
    inherit (hostOpts) hostName publicKeys extraConfig;

    enable = mkOption {
      type = types.bool;
      default = config.services.openssh.enable;
      description = ''
        Whether to enable SSH hive options.
        By default this mirrors services.openssh.enable.
        Disabling this option will avoid adding this node to the known hosts
        of other nodes in the hive (with the knowNodesPublicKeys option enabled)
      '';
    };

    host =
      hostOpts.host
      // {
        description =
          hostOpts.host.description
          + ''

            Defaults to node's networking.hostName.
            If networking.domain is set, uses config.networking.fqdn as well.
          '';
        default =
          lib.optional (config.networking.domain != null) config.networking.fqdn
          ++ [config.networking.hostName];
      };

    knowNodesPublicKeys = mkEnableOption ''
      Add the public keys of all nodes in the hive to this node's known hosts.
    '';

    trustedWithAgentForwarding = mkEnableOption ''
      Forward SSH agents between this node and all other nodes in the hive.
      Nodes with this option enabled can perform operations with the private SSH
      keys of anyone SSH'ing into them from such a node
    '';

    initrd = {
      enable = mkOption {
        type = types.bool;
        default = config.boot.initrd.network.enable && config.boot.initrd.network.ssh.enable;
        description = ''
          Whether to add an SSH host entry for this node's initrd SSH server
          to other nodes in the hive. This is primarily used for remotely
          unlocking encrypted disks. By default this mirrors whether initrd SSH
          is enabled on the node.
        '';
      };

      host =
        hostOpts.host
        // {
          description = ''
            The host pattern(s) that should be used to identify this node's initrd.
            Equivalent to ssh_config(5) Host keyword.
            The first entry is used as the HostKeyAlias, so the initrd's host keys
            are kept apart from the host keys of the booted system.
            Defaults to config.mich.hive.ssh.host, prefixed with "unlock.".
          '';
          default = map (host: "unlock.${host}") cfg.host;
        };

      publicKeys =
        hostOpts.publicKeys
        // {
          description = ''
            The expected SSH public keys of this node's initrd SSH server.
            These should differ from the booted system's host keys,
            as the initrd host keys are not stored encrypted.
          '';
        };

      extraConfig =
        hostOpts.extraConfig
        // {
          description = ''
            Extra ssh_config(5) options for this node's initrd host entry, e.g.
            `HostName` when the initrd host patterns don't resolve on their own.
            (Unlike setting hostName, this doesn't add to the Host patterns, so it
            can't shadow the booted system's entry.)

            By default, `RemoteCommand` is set to `systemd-tty-ask-password-agent`,
            the passphrase prompt (for encrypted disks) can be entered.
            If needed, you can obtain a rescue shell during initrd by using
            `ssh -o RemoteCommand=none <host>`.
            Set `extraConfig.RemoteCommand = "none"` to default to the rescue shell.
          '';
        };
    };
  };

  config.assertions = [
    {
      assertion = cfg.enable || !cfg.knowNodesPublicKeys;
      message = "config.mich.hive.ssh.knowNodesPublicKeys cannot be enabled without enabling config.mich.hive.ssh.enable";
    }
    {
      assertion = cfg.enable || !cfg.trustedWithAgentForwarding;
      message = "config.mich.hive.ssh.trustedWithAgentForwarding cannot be enabled without enabling config.mich.hive.ssh.enable";
    }
  ];

  config.mich.ssh.hosts = lib.mkIf cfg.enable (
    let
      publicKeysIfKnown = keys: lib.mkIf cfg.knowNodesPublicKeys keys;

      # Prefer the post-quantum host key of hosts which have one pinned.
      preferPostQuantum = keys:
        lib.optionalAttrs (
          cfg.knowNodesPublicKeys && lib.any (lib.hasPrefix "ssh-mldsa44-ed25519 ") keys
        ) ({
            HostKeyAlgorithms = "^ssh-mldsa44-ed25519";
          }
          # Host-bound authentication adds the server's host key to the data the
          # user's key signs. ML-DSA host keys are too big for gpg-agent, which
          # refuses to pass >476 bytes to smartcards ("agent refused operation").
          # Signatures are still bound to the host key through the session ID.
          # (openpgp-card-ssh-agent, used with sequoia-pgp, has no such limit.)
          // lib.optionalAttrs (config.mich.openpgp.implementation == "gnupg") {
            PubkeyAuthentication = "unbound";
          });

      # Nodes with SSH enabled, as "<node>"
      nodeHosts =
        lib.mapAttrs (
          name: node: let
            nodeCfg = node.config.mich.hive.ssh;
          in {
            inherit (nodeCfg) host hostName;
            publicKeys = publicKeysIfKnown nodeCfg.publicKeys;
            # Only forward agents if both this node & the other node are trusted
            extraConfig =
              lib.optionalAttrs (cfg.trustedWithAgentForwarding && nodeCfg.trustedWithAgentForwarding) {
                ForwardAgent = true;
              }
              // preferPostQuantum nodeCfg.publicKeys
              // nodeCfg.extraConfig;
          }
        )
        (lib.filterAttrs (_: node: node.config.mich.hive.ssh.enable) nodes);

      # Nodes with initrd SSH enabled (independent of SSH in the booted system),
      # as "<node>-initrd". Agents are deliberately never forwarded to these.
      initrdHosts =
        lib.mapAttrs' (
          name: node: let
            initrdCfg = node.config.mich.hive.ssh.initrd;
          in
            lib.nameValuePair "${name}-initrd" {
              inherit (initrdCfg) host;
              publicKeys = publicKeysIfKnown initrdCfg.publicKeys;
              extraConfig =
                {
                  User = "root";
                  Port = toString node.config.boot.initrd.network.ssh.port;
                  HostKeyAlias = builtins.head initrdCfg.host;
                  RemoteCommand = "systemd-tty-ask-password-agent";
                  RequestTTY = "yes";
                }
                // preferPostQuantum initrdCfg.publicKeys
                // initrdCfg.extraConfig;
            }
        )
        (lib.filterAttrs (_: node: node.config.mich.hive.ssh.initrd.enable) nodes);
    in
      nodeHosts // initrdHosts
  );
}
