# TODO Currently only accessible by SSH tunnel:
# ssh -L 8080:127.0.0.1:8080 albatros.michai.li
#
# The dashboard's rows are added via mich.monitoring.dashboard.rows
{
  config,
  lib,
  ilib,
  ...
}: {
  services.perses = {
    enable = true;
    listenAddress = "127.0.0.1";
    port = 8080;
    settings = {
      database.file.folder = "/var/lib/perses";
      provisioning.interval = "1m";
    };
  };

  systemd.services.perses.serviceConfig =
    ilib.systemd.hardening
    // ilib.systemd.loopbackOnly
    // {
      ProtectSystem = lib.mkForce "strict";
      PrivateUsers = true;
      UMask = lib.mkForce "0077";
    };

  mich.loopbackPolicy.listeners.perses.port = config.services.perses.port;

  # Overview of everything, first on the dashboard
  mich.monitoring.dashboard.rows.status = let
    i = ilib.monitoring.instance;
  in {
    order = 100;
    title = "Status";
    panels = [
      {
        kind = "StatChart";
        name = "Firing alerts";
        queries = [''count(ALERTS{alertstate="firing",alertname!="Watchdog"}) or vector(0)''];
      }
      {
        kind = "StatChart";
        name = "Failed units";
        queries = [''count(node_systemd_unit_state{${i},state="failed"} == 1) or vector(0)''];
      }
      {
        kind = "StatChart";
        name = "Failed probes";
        queries = ["count(probe_success == 0) or vector(0)"];
      }
      {
        kind = "StatChart";
        name = "Root filesystem used";
        unit = "percent-decimal";
        queries = [''1 - node_filesystem_avail_bytes{${i},mountpoint="/"} / node_filesystem_size_bytes{${i},mountpoint="/"}''];
      }
      {
        kind = "StatChart";
        name = "Uptime";
        unit = "days";
        queries = ["(time() - node_boot_time_seconds{${i}}) / 86400"];
      }
    ];
  };
}
