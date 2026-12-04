# Monitors whether the zones' serials on Knot & INWX's nameservers are identical
# as well as whether DNS(SEC) validates on public resolvers
{
  config,
  lib,
  ilib,
  ...
}: let
  cfg = config.mich.node.dns;
  zones = lib.attrNames cfg.zones;

  # blackbox's IP protocol, by the label ip
  ipProtocols = {
    ipv4 = "ip4";
    ipv6 = "ip6";
  };

  # Validating resolvers the dnssec exporter queries
  publicResolvers = ["1.1.1.1" "9.9.9.9"];

  dnssecExporterPort = 9204;

  # Blackbox module querying a zone's SOA from an authoritative nameserver
  soaModuleName = zone: ip: "dns_soa_${zone}_${ip}";
  soaModule = ip: protocol: zone: {
    name = soaModuleName zone ip;
    value = {
      prober = "dns";
      timeout = "5s";
      dns = {
        query_name = zone;
        query_type = "SOA";
        recursion_desired = false;
        preferred_ip_protocol = protocol;
        ip_protocol_fallback = false;
        valid_rcodes = ["NOERROR"];
        validate_answer_rrs.fail_if_none_matches_regexp = [".*\tSOA\t.*"];
      };
    };
  };

  soaTargets = zone:
    [
      {
        targets = [cfg.listenAddress];
        labels = {
          inherit zone;
          role = "primary";
          ip = "ipv4";
          __param_module = soaModuleName zone "ipv4";
        };
      }
    ]
    ++ map (ip: {
      targets = map (lib.removeSuffix ".") cfg.nameservers;
      labels = {
        inherit zone ip;
        role = "secondary";
        __param_module = soaModuleName zone ip;
      };
    }) (lib.attrNames ipProtocols);
in {
  config = lib.mkIf cfg.enable {
    mich.monitoring.blackbox.modules = lib.listToAttrs (
      lib.concatLists (lib.mapAttrsToList (ip: protocol: map (soaModule ip protocol) zones) ipProtocols)
    );

    services.prometheus.exporters.dnssec = {
      enable = true;
      listenAddress = "127.0.0.1:${toString dnssecExporterPort}";
      resolvers = map (r: "${r}:53") publicResolvers;
      configuration.records =
        map (zone: {
          inherit zone;
          record = "@";
          type = "SOA";
        })
        zones;
    };
    systemd.services.prometheus-dnssec-exporter.serviceConfig = {
      IPAddressAllow = ["localhost"] ++ publicResolvers;
      IPAddressDeny = "any";
      RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
    };
    # Scraped by its own job below (for the longer interval), not as a
    # mich.monitoring.scrapeTargets
    mich.loopbackPolicy.listeners.dnssec-exporter = {
      port = dnssecExporterPort;
      allowedServices = ["victoriametrics"];
    };

    services.victoriametrics.prometheusConfig.scrape_configs = [
      {
        job_name = "dnssec";
        # Queries public resolvers, which cache answers anyway
        scrape_interval = "5m";
        static_configs = [
          {
            targets = ["127.0.0.1:${toString dnssecExporterPort}"];
            labels.instance = config.networking.hostName;
          }
        ];
      }
      # Not via mich.monitoring.blackbox.probes, as the targets need labels &
      # each zone its own module
      {
        job_name = "blackbox-dns";
        scrape_interval = "1m";
        metrics_path = "/probe";
        static_configs = lib.concatMap soaTargets zones;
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

    # Nameservers not serving a zone at all are covered by ProbeFailed
    mich.monitoring.alerts.dns = let
      # Not just lower: after Knot lost its state, it starts over with
      # YYYYMMDD00, which secondaries ignore if it has a higher serial of the same day
      outdated = ''probe_dns_serial{job="blackbox-dns",role="secondary"} != on (zone) group_left max by (zone) (probe_dns_serial{job="blackbox-dns",role="primary"})'';
      validates = "max by (zone) (dnssec_zone_record_resolves)";
      signatureDays = "(min by (zone) (dnssec_zone_record_earliest_rrsig_expiry) - time()) / 86400";
      outdatedDescription = ''
        Secondaries aren't fetching the zone from Knot. Check Knot's log for
        failed NOTIFYs & transfers. Maybe the provider's transfer address changed (tcpdump port 53)?
        If secondaries' serial is higher (Knot lost its state), raise Knot's serial:
        knotc zone-begin, zone-set @ SOA with a higher serial, zone-commit.
        Secondaries stop serving the zone once the SOA expire timer (14 days) runs out.
      '';
      signatureDescription = ''
        Knot re-signs 14 days before signatures expire, & INWX should have fetched them.
        Check `knotc zone-status`, Knot's log, & whether INWX serves Knot's serial.
      '';
    in {
      DnsSecondaryOutdated = {
        expr = outdated;
        for = "15m";
        summary = "{{ $labels.instance }} ({{ $labels.ip }}) serves a different serial of {{ $labels.zone }} than Knot ({{ $value }})";
        description = outdatedDescription;
      };
      DnsSecondaryStale = {
        expr = outdated;
        for = "2d";
        severity = "critical";
        summary = "{{ $labels.instance }} ({{ $labels.ip }}) has served a different serial of {{ $labels.zone }} than Knot for 2 days ({{ $value }})";
        description = outdatedDescription;
      };
      DnssecValidationFailing = {
        expr = "${validates} == 0";
        for = "15m";
        severity = "critical";
        summary = "{{ $labels.zone }} doesn't validate on any public resolver";
        description = ''
          Either resolvers reject it (likely the DS at the registry doesn't match Knot's key, or
          the signatures expired), or the zone isn't signed. Check with `delv {{ $labels.zone }} SOA`
          or https://dnsviz.net/d/{{ $labels.zone }}/analyze/.
        '';
      };
      DnssecSignaturesExpiringSoon = {
        expr = "${signatureDays} < 10";
        for = "1h";
        summary = "The signatures of {{ $labels.zone }} expire in {{ $value | printf \"%.1f\" }} days";
        description = signatureDescription;
      };
      DnssecSignaturesExpiring = {
        expr = "${signatureDays} < 4";
        severity = "critical";
        summary = "The signatures of {{ $labels.zone }} expire in {{ $value | printf \"%.1f\" }} days";
        description = signatureDescription;
      };
    };

    mich.monitoring.dashboard.rows.dns = let
      i = ilib.monitoring.instance;
    in {
      order = 1400;
      title = "DNS";
      panels = [
        {
          name = "Zone serials";
          description = "On Knot (primary) & INWX's nameservers (secondaries)";
          queries = [[''probe_dns_serial{job="blackbox-dns",prober="$instance"}'' "{{zone}} on {{instance}} ({{ip}})"]];
        }
        {
          name = "Signatures valid for";
          unit = "days";
          description = "Earliest expiring signature, as served by public resolvers";
          queries = [["(min by (zone) (dnssec_zone_record_earliest_rrsig_expiry{${i}}) - time()) / 86400" "{{zone}}"]];
        }
        {
          name = "DNSSEC validation";
          description = "1 if the zone resolves & validates on the resolver";
          queries = [["min by (zone, resolver) (dnssec_zone_record_resolves{${i}})" "{{zone}} via {{resolver}}"]];
        }
      ];
    };
  };
}
