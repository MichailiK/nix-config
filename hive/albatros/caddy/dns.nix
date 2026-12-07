# Caddy manages its own DNS records in Knot's zones via RFC 2136 dynamic updates:
# - TXT records for ACME DNS-01 challenges
# - HTTPS records with its ECH configs
{
  config,
  lib,
  pkgs,
  ...
}: let
  dnsCfg = config.mich.node.dns;
  cfg = config.mich.node.caddy.dns;
  inherit (config.networking) domain;

  fqdn = name: lib.removeSuffix "." name + ".";
  inZone = name: lib.any (zone: name == zone || lib.hasSuffix ".${zone}" name) (lib.attrNames dnsCfg.zones);

  # Names of all sites Caddy serves via HTTPS (& thus gets certificates for)
  siteNames = lib.pipe (lib.attrValues config.services.caddy.virtualHosts) [
    (lib.concatMap (v: [v.hostName] ++ v.serverAliases))
    (lib.filter (h: !lib.hasPrefix "http://" h))
    (map (lib.removePrefix "https://"))
  ];
  wildcard = "*.${domain}";
  echPublicName = "ech.${domain}";

  certificateNames = siteNames ++ [echPublicName];
  # A wildcard certificate's challenge is at the parent's _acme-challenge
  challengeName = name: "_acme-challenge.${lib.removePrefix "*." name}";
  delegated = name: lib.elem name cfg.delegatedChallenges;
  delegatedChallengeName = name: "${challengeName name}.${domain}";
  challengeRecord = name:
    fqdn (
      if delegated name
      then delegatedChallengeName name
      else challengeName name
    );

  # Settings of Caddy's ACME issuer.
  acmeIssuerOptions = ''
    # Solve the challenges via the dns provider (configured above)
    dns
    # Caddy considers a record propagated as soon as one authoritative
    # nameserver serves it, but INWX's secondaries pick up changes at
    # different times (sometimes only ~1 min after the NOTIFY) & Let's
    # Encrypt queries them from multiple vantage points. So Caddy waits
    # before checking & letting Let's Encrypt validate.
    propagation_delay 2m
    profile tlsserver
  '';

  # Caddy only publishes HTTPS records for names managed in Knot with other
  # records, so not for wildcards & the public name
  echNames = lib.filter (n: !lib.hasPrefix "*." n && inZone n) siteNames;

  # TSIG key
  keyName = "caddy";
  # The key's secret, generated once per boot
  secretDir = "/run/caddy-tsig";
  secretFile = "${secretDir}/secret";
  # Knot include file defining the key, generated from the secret on start
  knotKeyFile = "/run/knot/caddy-tsig.conf";
  # Caddy's credential (LoadCredential=) containing the secret
  caddyKeyFile = "/run/credentials/caddy.service/tsig";

  generateKnotKeyFile = pkgs.writeShellScript "knot-caddy-tsig" ''
    set -eu
    umask 077
    secret=$(< "$CREDENTIALS_DIRECTORY/caddy-tsig")
    printf 'key:\n  - id: %s\n    algorithm: hmac-sha256\n    secret: %s\n' \
      ${lib.escapeShellArg keyName} "$secret" > ${knotKeyFile}
  '';

  # Knot ACL rule for Caddy's key. Only connections from albatros itself have
  # this source address.
  caddyAcl = rule:
    {
      address = [dnsCfg.listenAddress];
      key = keyName;
    }
    // rule;
  # Lets Caddy update only records of the given type & names
  caddyUpdateAcl = type: names:
    caddyAcl {
      action = ["update"];
      update-type = [type];
      update-owner = "name";
      update-owner-match = "equal";
      update-owner-name = names;
    };

  # Blackbox module querying Knot for a site's HTTPS record
  echModuleName = name: "dns_https_${name}";
  echModule = name:
    lib.nameValuePair (echModuleName name) {
      prober = "dns";
      timeout = "5s";
      dns = {
        query_name = name;
        query_type = "HTTPS";
        recursion_desired = false;
        preferred_ip_protocol = "ip4";
        ip_protocol_fallback = false;
        # A missing record is NOERROR without answers: the probe succeeds, so
        # it isn't reported as unreachable (ProbeFailed)
        valid_rcodes = ["NOERROR"];
      };
    };
in {
  options.mich.node.caddy.dns.delegatedChallenges = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [];
    example = ["www.example.org"];
    description = ''
      Sites (names of services.caddy.virtualHosts) outside Knot's zones, whose
      ACME DNS-01 challenges Caddy solves in Knot instead. Each needs this
      record at its own DNS provider:
      `_acme-challenge.<name> CNAME _acme-challenge.<name>.<networking.domain>.`
      Caddy can't publish their ECH configs (HTTPS records).
    '';
  };

  config = lib.mkIf dnsCfg.enable (lib.mkMerge [
    # TSIG key & Caddy's access to Knot
    {
      # Generate the secret once per boot, otherwise keep the existing one:
      # LoadCredential= isn't refreshed on reloads, hence Knot & Caddy only
      # pick up a new secret when restarted. To rotate without rebooting:
      # rm /run/caddy-tsig/secret && systemctl restart caddy-tsig-keygen knot caddy
      systemd.services.caddy-tsig-keygen = {
        description = "Generate the TSIG secret for Caddy's updates to Knot";
        before = ["knot.service" "caddy.service"];
        requiredBy = ["knot.service" "caddy.service"];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          UMask = "0077";
        };
        script = ''
          mkdir -p ${secretDir}
          if [ ! -s ${secretFile} ]; then
            head -c 32 /dev/urandom | base64 > ${secretFile}.tmp
            mv ${secretFile}.tmp ${secretFile}
          fi
        '';
      };

      services.knot.keyFiles = [knotKeyFile];
      systemd.services.knot.serviceConfig = {
        LoadCredential = ["caddy-tsig:${secretFile}"];
        # Before anything reads Knot's config, which includes the file
        ExecStartPre = lib.mkBefore [generateKnotKeyFile];
      };

      systemd.services.caddy.serviceConfig.LoadCredential = ["tsig:${secretFile}"];
      services.caddy.globalConfig = ''
        dns rfc2136 {
          key_name ${keyName}
          key_alg hmac-sha256
          key {file.${caddyKeyFile}}
          server ${dnsCfg.listenAddress}:53
        }
      '';

      # Reading the zones (the provider gets records via AXFR)
      services.knot.settings = {
        acl.caddy-read = caddyAcl {action = ["transfer"];};
        template.default.acl = ["caddy-read"];
      };
    }

    # ACME DNS-01 challenges
    {
      assertions = [
        {
          assertion = lib.all (n: inZone n || delegated n) certificateNames;
          message = "Caddy can only get certificates for names in Knot's zones (mich.node.dns.zones) or in mich.node.caddy.dns.delegatedChallenges, not: ${
            toString (lib.filter (n: !inZone n && !delegated n) certificateNames)
          }";
        }
        {
          assertion = lib.all (n: config.services.caddy.virtualHosts ? ${n}) cfg.delegatedChallenges;
          message = "mich.node.caddy.dns.delegatedChallenges must refer to sites in services.caddy.virtualHosts. There is no vhost for: ${
            toString (lib.filter (n: !config.services.caddy.virtualHosts ? ${n}) cfg.delegatedChallenges)
          }";
        }
      ];

      services.knot.settings = {
        acl.caddy-acme = caddyUpdateAcl "TXT" (lib.unique (map challengeRecord certificateNames));
        template.default.acl = ["caddy-acme"];
      };

      services.caddy.globalConfig = ''
        cert_issuer acme {
          ${acmeIssuerOptions}
        }
      '';

      services.caddy.virtualHosts =
        # certmagic uses the override as the TXT record's name, as is
        lib.genAttrs cfg.delegatedChallenges (name: {
          extraConfig = ''
            tls {
              issuer acme {
                ${acmeIssuerOptions}
                dns_challenge_override_domain ${delegatedChallengeName name}
              }
            }
          '';
        })
        // {
          # Abort on unknown subdomains. Wildcard certificates are only issued
          # via DNS-01.
          ${wildcard}.extraConfig = ''
            abort
          '';
        };
    }

    # ECH configs, published in the sites' HTTPS records
    {
      services.knot.settings = {
        acl.caddy-ech = caddyUpdateAcl "HTTPS" (map fqdn echNames);
        template.default.acl = ["caddy-ech"];
      };

      services.caddy.globalConfig = ''
        ech ${echPublicName}
      '';

      # Caddy publishes ECH configs when it (re)loads its config, & only retries
      # failed publications on the next (re)load or key rotation. Knot restarts
      # whenever its config changes & at boot. So Caddy reloads once Knot is up.
      systemd.services.caddy-ech-republish = {
        description = "Let Caddy publish its ECH configs once Knot is up";
        wantedBy = ["knot.service"];
        requires = ["knot.service"];
        after = ["knot.service" "knot-zone-sync.service" "caddy.service"];
        serviceConfig = {
          Type = "oneshot";
          # Only if Caddy is running
          ExecStart = "${config.systemd.package}/bin/systemctl try-reload-or-restart caddy.service";
        };
      };

      mich.monitoring.blackbox.modules = lib.listToAttrs (map echModule echNames);

      services.victoriametrics.prometheusConfig.scrape_configs = [
        {
          job_name = "blackbox-ech";
          scrape_interval = "5m";
          metrics_path = "/probe";
          static_configs =
            map (name: {
              targets = [dnsCfg.listenAddress];
              labels = {
                inherit name;
                __param_module = echModuleName name;
              };
            })
            echNames;
          relabel_configs = [
            {
              source_labels = ["__address__"];
              target_label = "__param_target";
            }
            {
              source_labels = ["__param_target"];
              target_label = "instance";
            }
            {
              target_label = "prober";
              replacement = config.networking.hostName;
            }
            {
              target_label = "__address__";
              replacement = "127.0.0.1:${toString config.services.prometheus.exporters.blackbox.port}";
            }
          ];
        }
      ];

      mich.monitoring.alerts.ech.EchNotPublished = {
        expr = ''probe_dns_answer_rrs{job="blackbox-ech"} == 0 and probe_success == 1'';
        for = "30m";
        summary = "{{ $labels.name }} has no HTTPS record with Caddy's ECH configs in Knot";
        description = ''
          Clients connect without ECH. Check `journalctl -u caddy --grep ech`
          for failed publications (e.g. refused by Knot's ACL, see `journalctl -u knot`).
          If the record got lost (e.g. with Knot's state), make Caddy publish again
          with new ECH keys: `rm -r /var/lib/caddy/.local/share/caddy/ech && systemctl restart caddy`
        '';
      };
    }
  ]);
}
