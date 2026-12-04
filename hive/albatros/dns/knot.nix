# Knot is used as a hidden primary DNS server. Knot signs the zones (DNSSEC)
# and INWX's secondaries fetch them via AXFR/IXFR.
#
# Every zone is signed with one or more keys (CSKs, mich.node.dns.zones.<zone>.dnssecKeys)
# Generate one using: `openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-384`
#
# To roll over without downtime, add the new key with timers & wait at least the
# zone's longest TTL (usually 1 day for SOA, NS & DNSKEY) between these steps:
# 1. pre_active: signs the zone, but isn't published
# 2. publish, ready & active (same time): DNSKEY is published, too
# 3. Add its DS at the registry, next to the old one
# All timers should be provided, as keymgr defaults publish & active to now.
#
# Knot never generates keys automatically.
# Keys that were replaced in the secrets have to be removed from Knot by hand:
# keymgr <zone> list
# keymgr <zone> delete <key ID>
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.mich.node.dns;
  secrets = config.mich.hive.secrets.paths;
  zones = lib.attrNames cfg.zones;

  # Knot include file defining the TSIG key shared with the secondaries:
  # ```yaml
  # key:
  #   - id: <mich.node.dns.transferKeyName>
  #     algorithm: hmac-sha256
  #     secret: <base64>
  # ```
  tsigSecretName = "knot-transfer-tsig.conf";

  # Private DNSSEC keys of all zones
  dnssecKeys = lib.concatMap (zone: map (key: key // {inherit zone;}) cfg.zones.${zone}.dnssecKeys) zones;
  knotSecrets = [tsigSecretName] ++ map (key: key.secret) dnssecKeys;

  # INWX's (only documented) source of zone transfers & destination for NOTIFYs:
  # https://kb.inwx.com/en-us/3-nameserver/116-can-i-use-my-nameserver-as-hidden-primary
  inwxTransferAddress = "185.181.104.96";

  # Importing a key again is a no-op, as the key ID is derived from the key &
  # the timestamps are fixed. A timestamp of 0 would mean "never".
  importDnssecKeys = pkgs.writeShellScript "knot-import-dnssec-keys" ''
    set -eu
    ${lib.concatMapStrings (key: ''
        ${lib.getExe' config.services.knot.package "keymgr"} \
          --config=${config.environment.etc."knot/knot.conf".source} \
          ${lib.escapeShellArgs ([key.zone "import-pem" secrets.${key.secret} "algorithm=${key.algorithm}" "ksk=yes" "zsk=yes"]
            ++ lib.mapAttrsToList (name: time: "${name}=${time}") key.timers)}
      '')
      dnssecKeys}
  '';
in {
  config = lib.mkIf cfg.enable {
    assertions =
      map (key: {
        assertion = secrets ? ${key.secret};
        message = "DNS zone ${key.zone} has no DNSSEC key (secret ${key.secret})";
      })
      dnssecKeys;

    mich.hive.secrets = {
      owner = lib.genAttrs knotSecrets (_: "knot");
      permissions = lib.genAttrs knotSecrets (_: "0400");
    };

    services.knot = {
      enable = true;
      keyFiles = [secrets.${tsigSecretName}];
      settings = {
        server = {
          listen = ["${cfg.listenAddress}@53"];
          # Neither reveal the server's host name nor its version (CHAOS queries)
          identity = "";
          version = "";
        };

        remote.secondaries = {
          address = ["${inwxTransferAddress}@53"];
          key = cfg.transferKeyName;
        };

        acl.secondaries-transfer = {
          address = [inwxTransferAddress];
          key = cfg.transferKeyName;
          action = ["transfer"];
        };

        policy.default = {
          manual = true;
          algorithm = "ecdsap256sha256";
          # RFC 9276: no extra iterations & no salt
          nsec3 = true;
          nsec3-iterations = 0;
          nsec3-salt-length = 0;
          # Signatures are refreshed 14 days before they expire, so they stay
          # valid for at least the SOA expire timer (14 days) while Knot is down
          rrsig-lifetime = "30d";
          rrsig-refresh = "14d";
        };

        template.default = {
          semantic-checks = true;
          # Zones live in the journal only & are synced by knot-zone-sync
          # (./zone-sync.nix). Zone files are neither read nor written by Knot.
          zonefile-load = "none";
          zonefile-sync = -1;
          journal-content = "all";
          serial-policy = "dateserial"; # YYYYMMDDnn

          dnssec-signing = true;
          dnssec-policy = "default";

          notify = ["secondaries"];
          acl = ["secondaries-transfer"];
        };

        # ./zone-sync.nix manages the zone's contents/records
        zone = lib.genAttrs zones (_: {});
      };
    };

    systemd.services.knot = {
      wants = ["network-online.target"];
      after = ["network-online.target"];
      serviceConfig = {
        Restart = lib.mkForce "on-failure";
        RestartSec = "30s";
        ExecStartPre = [importDnssecKeys];
        SocketBindAllow = ["tcp:53" "udp:53"];
        SocketBindDeny = "any";
      };
    };

    # Only INWX may reach Knot
    networking.firewall.extraInputRules = ''
      ip saddr ${inwxTransferAddress} meta l4proto { tcp, udp } th dport 53 accept
    '';
  };
}
