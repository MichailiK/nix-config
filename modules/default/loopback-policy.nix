# Default-deny policy for TCP connections over loopback (localhost),
# so local services can only reach the listeners of other services they're
# explicitly allowed to.
#
# Clients are identified by the systemd service (cgroup) of the connecting
# process (the socket's owner): systemd adds each client service's cgroup ID to
# an nftables set while it runs (NFTSet=). Reloading the firewall recreates the
# table & thereby empties the sets, so they're refilled afterwards.
#
# Always allowed:
# - Public ports (networking.firewall.allowedTCPPorts), reachable anyway
# - The admins (root & any other defined `adminUsers`)
# - (Already established connections are unaffected)
#
# Denied connections are logged to the kernel & can be viewed using
# `journalctl --dmesg --grep loopback-policy`
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.loopbackPolicy;

  # systemd ignores NFTSet= entries whose table or set names contain
  # characters other than alphanumerics & `/\_.`
  table = "loopback_policy";
  setOf = service: "client_${lib.replaceStrings ["-" "@" ":"] ["_" "_" "_"] service}";
  quoteList = names: lib.concatMapStringsSep ", " (n: ''"${n}"'') names;
  chainOf = name: "listener-${name}";
  listeners = lib.attrsToList cfg.listeners;
  admins = lib.unique (["root"] ++ cfg.adminUsers);
  clients = lib.unique (lib.concatMap (l: l.value.allowedServices) listeners);
  publicPorts = config.networking.firewall.allowedTCPPorts;

  # A service's cgroup, relative to /sys/fs/cgroup, following its slice's
  # hierarchy (a-b.slice is nested in a.slice)
  cgroupOf = service: let
    slice = config.systemd.services.${service}.serviceConfig.Slice or "system.slice";
    parts = lib.splitString "-" (lib.removeSuffix ".slice" slice);
    slices = lib.genList (i: "${lib.concatStringsSep "-" (lib.take (i + 1) parts)}.slice") (lib.length parts);
  in
    lib.concatStringsSep "/" (slices ++ ["${service}.service"]);
  # The cgroup's depth, which the socket's cgroup is matched at
  levelOf = service: lib.length (lib.splitString "/" (cgroupOf service));

  # Adds the cgroup IDs (their inode numbers) of the running client services.
  # A cgroup removed meanwhile leaves a stale ID, which is harmless.
  refillSets = pkgs.writeShellScript "loopback-policy-refill-sets" ''
    PATH=${lib.makeBinPath [pkgs.coreutils pkgs.nftables]}
    elements=$(
      ${lib.concatMapStrings (service: ''
        if id=$(stat -c %i /sys/fs/cgroup/${lib.escapeShellArg (cgroupOf service)} 2>/dev/null); then
          echo "add element inet ${table} ${setOf service} { $id }"
        fi
      '')
      clients}
    )
    if [ -n "$elements" ]; then
      nft -f - <<< "$elements"
    fi
  '';
in {
  options.mich.loopbackPolicy = {
    enable = lib.mkEnableOption "restricting TCP connections over loopback";
    enforce = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Whether to enforce the policy.
        If disabled, policy violations are only logged.
      '';
    };
    adminUsers = mkOption {
      type = types.listOf types.str;
      default = [];
      description = "Users (besides root) that may connect to any port.";
    };
    listeners = mkOption {
      default = {};
      description = "TCP listeners reachable over loopback, by name.";
      type = types.attrsOf (types.submodule {
        options = {
          port = mkOption {type = types.port;};
          allowedServices = mkOption {
            type = types.listOf types.str;
            default = [];
            example = ["vmalert"];
            description = "systemd services (without .service) allowed to connect.";
          };
          allowAll = mkOption {
            type = types.bool;
            default = false;
            description = "Whether anyone may connect.";
          };
        };
      });
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = let
      sharedPorts = lib.filterAttrs (_: ls: lib.length ls > 1) (lib.groupBy (l: toString l.value.port) listeners);
      publicListeners = lib.filter (l: lib.elem l.value.port publicPorts) listeners;
    in [
      {
        assertion = config.networking.nftables.enable;
        message = "mich.loopbackPolicy: loopback policy depends on nftables. enable with networking.nftables.enable";
      }
      {
        assertion = sharedPorts == {};
        message = "mich.loopbackPolicy: multiple listeners use the same port: ${
          lib.concatStringsSep "; " (lib.mapAttrsToList (port: ls: "${port} (${lib.concatMapStringsSep ", " (l: l.name) ls})") sharedPorts)
        }";
      }
      {
        assertion = publicListeners == [];
        message = "mich.loopbackPolicy: listeners must not use public ports, as they are always allowed: ${
          lib.concatMapStringsSep ", " (l: "${l.name} (${toString l.value.port})") publicListeners
        }";
      }
      {
        assertion = lib.allUnique (map setOf clients);
        message = "mich.loopbackPolicy: client services' names collide once sanitized for nftables (${toString clients})";
      }
    ];

    systemd.services =
      lib.genAttrs clients (service: {
        serviceConfig.NFTSet = ["cgroup:inet:${table}:${setOf service}"];
      })
      // {
        # Non-fatal, as failing would take the whole firewall down
        nftables.serviceConfig = {
          ExecStartPost = lib.mkAfter ["-${refillSets}"];
          ExecReload = lib.mkAfter ["-${refillSets}"];
        };
      };

    # systemd-resolved's stub resolver, which is (also) reachable via TCP
    mich.loopbackPolicy.listeners.resolved-stub = lib.mkIf config.services.resolved.enable {
      port = 53;
      allowAll = true;
    };

    networking.nftables.tables.${table} = {
      family = "inet";
      content = ''
        ${lib.optionalString (publicPorts != []) ''
          set public-ports {
            type inet_service
            elements = { ${lib.concatMapStringsSep ", " toString publicPorts} }
          }
        ''}
        ${lib.concatMapStrings (service: ''
            set ${setOf service} {
              type cgroupsv2
            }
          '')
          clients}
        chain deny {
          log prefix "loopback-policy: " level info flags skuid
          ${
          if cfg.enforce
          then "reject with tcp reset"
          else "accept"
        }
        }

        ${lib.concatMapStrings (l:
          lib.optionalString (!l.value.allowAll) ''
            chain ${chainOf l.name} {
              ${lib.concatMapStrings (service: ''
                socket cgroupv2 level ${toString (levelOf service)} @${setOf service} accept
              '')
              l.value.allowedServices}
              meta skuid { ${quoteList admins} } accept
              jump deny
            }
          '')
        listeners}
        chain output {
          type filter hook output priority filter; policy accept;
          oifname != "lo" accept
          ct state != new accept
          meta l4proto != tcp accept
          ${lib.optionalString (publicPorts != []) "tcp dport @public-ports accept"}
          tcp dport vmap { ${lib.concatMapStringsSep ", " (l: "${toString l.value.port} : ${
            if l.value.allowAll
            then "accept"
            else "jump ${chainOf l.name}"
          }")
          listeners} }
          meta skuid { ${quoteList admins} } accept
          jump deny
        }
      '';
    };

    # The ruleset's check runs in Nix's build sandbox, which only knows the root
    # user & whose kernel lacks cgroups
    networking.nftables.preCheckRuleset = ''
      sed -E \
        -e 's/meta skuid \{[^}]*\}/meta skuid { "root" }/g' \
        -e 's/socket cgroupv2 level [0-9]+ @[^ ]+/meta mark 0/g' \
        -i ruleset.conf
    '';
  };
}
