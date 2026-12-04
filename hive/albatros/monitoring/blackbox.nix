# Probes of albatros' public endpoints, from the outside (well, from albatros'
# public addresses), over both IPv4 & IPv6, as both are expected to work.
{
  config,
  lib,
  ...
}: let
  httpsProbes = [
    "https://michai.li"
    "https://irc.michai.li"
    "https://ntfy.michai.li/v1/health"
  ];
  tlsProbes = [
    "irc.michai.li:6697"
  ];

  https = ip: {
    prober = "http";
    timeout = "10s";
    http = {
      preferred_ip_protocol = ip;
      ip_protocol_fallback = false;
      fail_if_not_ssl = true;
    };
  };
  tls = ip: {
    prober = "tcp";
    timeout = "10s";
    tcp = {
      preferred_ip_protocol = ip;
      ip_protocol_fallback = false;
      tls = true;
    };
  };

  certDays = "(probe_ssl_earliest_cert_expiry - time()) / 86400";
in {
  services.prometheus.exporters.blackbox = {
    enable = true;
    listenAddress = "127.0.0.1";
  };

  # Probes go to albatros' own public addresses, so no loopbackOnly here
  systemd.services.prometheus-blackbox-exporter.serviceConfig = {
    # Only needed for ICMP probes, which aren't used
    AmbientCapabilities = lib.mkForce [];
    CapabilityBoundingSet = lib.mkForce [""];
    ProtectProc = "invisible";
    ProcSubset = "pid";
    SystemCallFilter = ["@system-service" "~@privileged" "~@resources"];
    SystemCallErrorNumber = "EPERM";
  };

  mich.monitoring = {
    scrapeTargets.blackbox.port = config.services.prometheus.exporters.blackbox.port;

    blackbox = {
      modules = {
        https_ipv4 = https "ip4";
        https_ipv6 = https "ip6";
        tls_ipv4 = tls "ip4";
        tls_ipv6 = tls "ip6";
      };
      probes = {
        https_ipv4 = httpsProbes;
        https_ipv6 = httpsProbes;
        tls_ipv4 = tlsProbes;
        tls_ipv6 = tlsProbes;
      };
    };

    alerts.probes = {
      ProbeFailed = {
        expr = "probe_success == 0";
        for = "5m";
        severity = "critical";
        summary = "{{ $labels.instance }} is unreachable ({{ $labels.job }})";
      };
      CertificateExpiringSoon = {
        expr = "${certDays} < 7";
        for = "1h";
        summary = "The certificate of {{ $labels.instance }} expires in {{ $value | printf \"%.1f\" }} days";
        description = "Caddy should have renewed it by now, check its logs.";
      };
      CertificateExpiring = {
        expr = "${certDays} < 2";
        severity = "critical";
        summary = "The certificate of {{ $labels.instance }} expires in {{ $value | printf \"%.1f\" }} days";
      };
    };

    dashboard.rows.probes = {
      order = 300;
      title = "Probes";
      panels = [
        {
          name = "Probe duration";
          unit = "seconds";
          width = 12;
          queries = [["probe_duration_seconds" "{{instance}} ({{job}})"]];
        }
        {
          name = "Probe success";
          unit = "percent-decimal";
          width = 12;
          queries = [["avg_over_time(probe_success[$__rate_interval])" "{{instance}} ({{job}})"]];
        }
      ];
    };
  };
}
