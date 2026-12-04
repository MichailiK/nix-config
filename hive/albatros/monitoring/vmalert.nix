# TODO Currently only accessible by SSH tunnel:
# ssh -L 8880:127.0.0.1:8880 albatros.michai.li
#
# Rules are added via mich.monitoring.alerts
{
  config,
  ilib,
  ...
}: let
  port = 8880;
  victoriametricsUrl = "http://${config.services.victoriametrics.listenAddress}";
in {
  services.vmalert.instances."" = {
    enable = true;
    settings = {
      "httpListenAddr" = "127.0.0.1:${toString port}";
      "datasource.url" = victoriametricsUrl;
      # Persists alert states in VictoriaMetrics, restored after a restart
      "remoteWrite.url" = victoriametricsUrl;
      "remoteRead.url" = victoriametricsUrl;
      "notifier.url" = ["http://127.0.0.1:${toString config.services.prometheus.alertmanager.port}"];
      "external.url" = "http://localhost:${toString port}"; # through the SSH tunnel
    };
  };

  systemd.services.vmalert.serviceConfig =
    ilib.systemd.hardening
    // ilib.systemd.loopbackOnly
    // {
      RestrictAddressFamilies = ["AF_INET" "AF_INET6"];
      PrivateUsers = true;
      UMask = "0077";
    };

  mich.monitoring = {
    scrapeTargets.vmalert = {inherit port;};

    alerts.meta.AlertRuleEvaluationFailing = {
      expr = "increase(vmalert_alerting_rules_errors_total[10m]) >= 5";
      summary = "Rule {{ $labels.alertname }} in group {{ $labels.group }} fails to evaluate";
      description = "A broken rule never fires. Check the rule's last error in vmalert.";
    };
  };
}
