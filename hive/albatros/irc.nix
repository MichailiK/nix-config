{
  config,
  pkgs,
  lib,
  ilib,
  ...
}: let
  # For channels with more than 10k messages, delete messages older than
  # 90 days while keeping the newest 10k messages.
  pruneMessagesSql = pkgs.writeText "soju-prune-messages.sql" ''
    DELETE FROM "Message" m
    USING (
      SELECT id FROM (
        SELECT id, time,
               row_number() OVER (PARTITION BY target ORDER BY time DESC, id DESC) AS rn
        FROM "Message"
      ) s
      WHERE rn > 10000 AND time < now() - interval '90 days'
    ) d
    WHERE m.id = d.id;
  '';

  patchedGamja = pkgs.runCommandLocal "${pkgs.gamja.name}_patched" {} ''
    cp -rT ${pkgs.gamja} $out
    chmod -R +w $out
    cd $out

    jsFile=$(ls source.*.js  | grep -v '\.map$' | head -n1)
    cssFile=$(ls source.*.css | grep -v '\.map$' | head -n1)

    jsHash="sha256-$(${lib.getExe pkgs.openssl} dgst -sha256 -binary "$jsFile"  | ${lib.getExe pkgs.openssl} base64 -A)"
    cssHash="sha256-$(${lib.getExe pkgs.openssl} dgst -sha256 -binary "$cssFile" | ${lib.getExe pkgs.openssl} base64 -A)"

    # Remove the CSP <meta> tag from the original HTML
    ${lib.getExe pkgs.gnused} -i \
      's|<meta http-equiv="Content-Security-Policy"[^>]*>||' \
      index.html

    # Add SRI hash of the stylesheet in the original HTML
    ${lib.getExe pkgs.gnused} -i \
      "s|<link rel=\"stylesheet\" href=\"$cssFile\"|<link rel=\"stylesheet\" href=\"$cssFile\" integrity=\"$cssHash\" crossorigin=\"anonymous\"|" \
      index.html

    # Add SRI hash of the script to the original HTML
    ${lib.getExe pkgs.gnused} -i \
      "s|<script type=\"module\" src=\"$jsFile\"|<script type=\"module\" src=\"$jsFile\" integrity=\"$jsHash\" crossorigin=\"anonymous\"|" \
      index.html

    echo -n "$jsHash"  > $out/.js-sri
    echo -n "$cssFile" > $out/.css-filename

    # A bit silly to configure gamja here but this is for my personal use anyway
    echo -n '{"server":{"auth":"mandatory"}}' > $out/config.json
  '';
in {
  # Most of this is "inspired" from
  # https://codeberg.org/emersion/soju/src/commit/84ca9cf64007e1f432d986bde59505e33545f30c/contrib/caddy.md
  services.soju = {
    enable = true;
    package = pkgs.soju.overrideAttrs (old: {
      patches =
        (old.patches or [])
        ++ [
          # Trust `Forwarded`/`X-Forwarded-For` on WebSocket connections over
          # Unix sockets, so gamja/web IRC clients show up with their IP
          ./soju-websocket-proxy-unix.patch
        ];
    });
    listen = [
      "unix:///run/soju/irc.sock"
      "http+unix:///run/soju/http.sock"
      "ident://"
    ];
    hostName = "irc.michai.li";
    messageStoreDriver = "db";
    extraConfig = ''
      db postgres "host=/run/postgresql dbname=soju"
      accept-proxy-unix true
    '';
  };

  # soju creates unix sockets with mode 0775, owned by its (dynamic) user & group.
  # A static group is needed to let Caddy use the sockets.
  users.groups.soju-sockets = {};
  systemd.services.caddy.serviceConfig = {
    SupplementaryGroups = ["soju-sockets"];
    SocketBindAllow = ["tcp:6697"]; # layer4 IRC listener below
  };

  # soju (a DynamicUser named "soju") authenticates via peer authentication
  services.postgresql = {
    ensureDatabases = ["soju"];
    ensureUsers = [
      {
        name = "soju";
        ensureDBOwnership = true;
      }
    ];
  };

  systemd.services.soju = {
    requires = ["postgresql.target"];
    after = ["postgresql.target"];
    serviceConfig = {
      Group = "soju-sockets";

      # Allows soju to only listen on tcp/113 (ident)
      AmbientCapabilities = ["CAP_NET_BIND_SERVICE"];
      CapabilityBoundingSet = ["CAP_NET_BIND_SERVICE"];
      SocketBindAllow = ["tcp:113"];
      SocketBindDeny = "any";

      RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
      PrivateDevices = true;
      ProtectClock = true;
      ProtectControlGroups = true;
      ProtectHostname = true;
      ProtectKernelLogs = true;
      ProtectKernelModules = true;
      ProtectKernelTunables = true;
      ProtectProc = "invisible";
      ProcSubset = "pid";
      RestrictNamespaces = true;
      RestrictRealtime = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
      SystemCallFilter = ["@system-service" "~@privileged"];
      SystemCallErrorNumber = "EPERM";
      UMask = "0077";
    };
  };

  systemd.services.soju-prune-messages = {
    description = "Prune old soju messages";
    requires = ["postgresql.target"];
    after = ["postgresql.target"];
    serviceConfig =
      ilib.systemd.hardening
      // {
        Type = "oneshot";
        User = "postgres";
        ExecStart = "${lib.getExe' config.services.postgresql.package "psql"} --dbname=soju --set=ON_ERROR_STOP=1 --file=${pruneMessagesSql}";

        PrivateNetwork = true;
        RestrictAddressFamilies = ["AF_UNIX"];
        UMask = "0077";
      };
  };
  systemd.timers.soju-prune-messages = {
    wantedBy = ["timers.target"];
    timerConfig = {
      OnCalendar = "*-*-* 00:00:00";
      Persistent = true;
    };
  };

  networking.firewall.allowedTCPPorts = [113 6697];

  services.caddy = {
    globalConfig = ''
      layer4 {
        # Listen on all addresses: a host name here makes Caddy bind to the
        # address it resolves to. The certificate is picked via SNI.
        :6697 {
          route {
            tls {
              connection_policy {
                alpn irc
              }
            }
            proxy {
              proxy_protocol v2
              upstream unix//run/soju/irc.sock
            }
          }
        }
      }
    '';

    virtualHosts."irc.michai.li".extraConfig = ''
      header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"

      @soju {
        path /socket
        path /uploads
        path /uploads/*
      }
      reverse_proxy @soju unix//run/soju/http.sock

      redir /index.html / 301

      header X-Content-Type-Options "nosniff"
      header Cross-Origin-Resource-Policy "same-site"

      @root path /
      header @root Content-Security-Policy "${lib.join "; " [
        "default-src 'none'"
        "base-uri 'none'"
        "form-action 'none'"
        "frame-ancestors 'none'"
        "script-src '${builtins.readFile "${patchedGamja}/.js-sri"}'"
        "style-src https://irc.michai.li/${builtins.readFile "${patchedGamja}/.css-filename"}"
        "manifest-src https://irc.michai.li/manifest.webmanifest"
        "connect-src 'self'"
        "upgrade-insecure-requests"
      ]}"
      header @root Referrer-Policy "no-referrer"

      # Serve gamja files
      root * ${patchedGamja}
      file_server {
        hide .js-sri .css-filename
      }
    '';
  };
}
