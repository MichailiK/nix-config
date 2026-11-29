# Allows systemd to bind Caddy's HTTP(S) sockets, so Caddy needs no capabilities
{
  config,
  options,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.node.caddy.socketActivation;
  caddyCfg = config.services.caddy;

  # Caddy only knows sockets by fd number
  listeners = lib.imap0 (i: l: l // {fd = toString (3 + i);}) [
    {
      name = "http";
      port = caddyCfg.httpPort;
      datagram = false;
    }
    {
      name = "https";
      port = caddyCfg.httpsPort;
      datagram = false;
    }
    {
      name = "quic";
      port = caddyCfg.httpsPort;
      datagram = true;
    }
  ];
  fd = lib.listToAttrs (map (l: lib.nameValuePair l.name l.fd) listeners);

  # The order of fds from multiple socket units is undefined, so move them to
  # the numbers above by their FileDescriptorName.
  remapFds = pkgs.writeShellScript "caddy-remap-fds" ''
    set -euo pipefail
    expected=(${lib.escapeShellArgs (map (l: l.name) listeners)})

    if [[ ''${LISTEN_PID:-} != "$$" ]]; then
      echo "caddy-remap-fds: not socket-activated" >&2
      exit 1
    fi

    IFS=: read -ra names <<< "$LISTEN_FDNAMES"
    if (( ''${#names[@]} != ''${#expected[@]} )); then
      echo "caddy-remap-fds: expected sockets ''${expected[*]}, got ''${names[*]}" >&2
      exit 1
    fi

    # Move the received fds out of the way first
    parked=()
    for i in "''${!names[@]}"; do
      exec {p}<&"$((3 + i))"
      eval "exec $((3 + i))<&-"
      parked+=("$p")
    done

    for j in "''${!expected[@]}"; do
      for i in "''${!names[@]}"; do
        if [[ ''${names[i]} == "''${expected[j]}" ]]; then
          eval "exec $((3 + j))<&''${parked[i]}"
          continue 2
        fi
      done
      echo "caddy-remap-fds: missing socket ''${expected[j]}" >&2
      exit 1
    done

    for p in "''${parked[@]}"; do
      eval "exec $p<&-"
    done

    LISTEN_FDNAMES=$(IFS=:; echo "''${expected[*]}")
    export LISTEN_FDNAMES
    exec "$@"
  '';

  vhosts = lib.attrValues caddyCfg.virtualHosts;
  # Automatic HTTP->HTTPS redirects need Caddy to bind port 80 itself, so
  # they're replaced with a site on the HTTP socket.
  redirectHosts = lib.pipe vhosts [
    (lib.concatMap (v: [v.hostName] ++ v.serverAliases))
    (lib.filter (h: !lib.hasPrefix "http://" h))
    (map (lib.removePrefix "https://"))
  ];
in {
  options.mich.node.caddy.socketActivation = {
    enable = lib.mkEnableOption "systemd socket activation for Caddy's HTTP(S) listeners";
    udpBufferSize = mkOption {
      type = types.str;
      # quic-go wants at least 7 MiB: https://github.com/quic-go/quic-go/wiki/UDP-Buffer-Sizes
      default = "7M";
      description = "Receive and send buffer size of the QUIC socket, in systemd's ReceiveBuffer= syntax.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = caddyCfg.settings == {} && caddyCfg.configFile == options.services.caddy.configFile.default;
        message = "mich.node.caddy.socketActivation only works with Caddy's generated Caddyfile";
      }
      {
        assertion = lib.all (v: v.listenAddresses == []) vhosts;
        message = "mich.node.caddy.socketActivation: virtual hosts must not set listenAddresses, they would bypass the sockets";
      }
      {
        assertion = lib.all (h: !lib.hasInfix ":" h) redirectHosts;
        message = "mich.node.caddy.socketActivation: virtual hosts must not specify a port";
      }
    ];

    systemd.sockets = lib.listToAttrs (map (l:
      lib.nameValuePair "caddy-${l.name}" {
        description = "Caddy ${l.name} socket";
        wantedBy = ["sockets.target"];
        listenStreams = lib.optional (!l.datagram) (toString l.port);
        listenDatagrams = lib.optional l.datagram (toString l.port);
        socketConfig =
          {
            Service = "caddy.service";
            FileDescriptorName = l.name;
          }
          # Only for UDP. On TCP this would pin the buffer & disable autotuning
          // lib.optionalAttrs l.datagram {
            ReceiveBuffer = cfg.udpBufferSize;
            SendBuffer = cfg.udpBufferSize;
          };
      })
    listeners);

    systemd.services.caddy.serviceConfig = {
      Sockets = map (l: "caddy-${l.name}.socket") listeners;
      # Same as the NixOS module's ExecStart, but through remapFds
      # https://github.com/NixOS/nixpkgs/blob/e713fda5ec9fad59317d86214b1ee646a11896ea/nixos/modules/services/web-servers/caddy/default.nix#L466-L478
      ExecStart = lib.mkForce [
        ""
        (lib.concatStringsSep " " (
          [remapFds (lib.getExe caddyCfg.package) "run" "--config" "/etc/caddy/caddy_config"]
          ++ lib.optionals (caddyCfg.adapter != null) ["--adapter" caddyCfg.adapter]
          ++ lib.optional caddyCfg.resume "--resume"
        ))
      ];
      AmbientCapabilities = [""];
      CapabilityBoundingSet = [""];
    };

    services.caddy = {
      globalConfig = ''
        auto_https disable_redirects
        default_bind fd/${fd.https} {
          protocols h1 h2
        }
        default_bind fdgram/${fd.quic} {
          protocols h3
        }
      '';
      extraConfig = lib.optionalString (redirectHosts != []) ''
        ${lib.concatMapStringsSep ", " (h: "http://${h}") redirectHosts} {
          bind fd/${fd.http}
          redir https://{host}{uri} 308
        }
      '';
    };
  };
}
