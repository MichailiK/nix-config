# TODO Currently only accessible by SSH tunnel:
# ssh -L 8428:127.0.0.1:8428 albatros.michai.li
#
# Local scrape targets are added via mich.monitoring.scrapeTargets
{
  config,
  lib,
  ilib,
  ...
}: let
  port = 8428;
in {
  services.victoriametrics = {
    enable = true;
    listenAddress = "127.0.0.1:${toString port}";
    retentionPeriod = "2y";
    extraOptions = [
      "-selfScrapeInterval=30s"
      "-selfScrapeInstance=${config.networking.hostName}"
    ];
    prometheusConfig.global.scrape_interval = "30s";
  };

  systemd.services.victoriametrics.serviceConfig =
    ilib.systemd.loopbackOnly
    // {
      ProtectSystem = lib.mkForce "strict";
      CapabilityBoundingSet = [""];
      SystemCallErrorNumber = "EPERM";
      UMask = "0077";
    };

  mich.loopbackPolicy.listeners.victoriametrics = {
    inherit port;
    allowedServices = ["victoriametrics" "vmalert" "perses"];
  };

  mich.monitoring.alerts.meta.TargetDown = {
    expr = "up == 0";
    for = "5m";
    severity = "critical";
    summary = "{{ $labels.job }} on {{ $labels.instance }} can't be scraped";
  };
}
