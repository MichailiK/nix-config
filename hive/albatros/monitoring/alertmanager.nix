# TODO Currently only accessible by SSH tunnel:
# ssh -L 9093:127.0.0.1:9093 albatros.michai.li
#
# Notifies via ntfy (./ntfy.nix)
{
  config,
  lib,
  ilib,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.node.alertmanager;
  port = config.services.prometheus.alertmanager.port;

  # The ntfy topic alerts are published.
  ntfyTopic = "alerts";
  # The topic the Watchdog alert is sent to as a heartbeat, which other nodes
  # check (michaili-pi)
  ntfyHeartbeatTopic = "heartbeat";

  ntfyWebhook = topic: {
    url = "http://${config.services.ntfy-sh.settings.listen-http}/${topic}?template=alertmanager-concise";
    http_config = lib.optionalAttrs (cfg.ntfyTokenFile != null) {
      authorization.credentials_file = "/run/credentials/alertmanager.service/ntfy-token";
    };
  };
in {
  options.mich.node.alertmanager.ntfyTokenFile = mkOption {
    type = types.nullOr types.path;
    default = null;
    description = "File containing the ntfy access token Alertmanager publishes with.";
  };

  config = {
    services.prometheus.alertmanager = {
      enable = true;
      listenAddress = "127.0.0.1";
      webExternalUrl = "http://localhost:${toString port}"; # through the SSH tunnel
      # Disables clustering, which would otherwise listen on 0.0.0.0:9094
      extraFlags = ["--cluster.listen-address="];
      configuration = {
        route = {
          receiver = "ntfy";
          group_by = ["alertname" "instance"];
          group_wait = "30s";
          group_interval = "5m";
          repeat_interval = "12h";
          routes = [
            {
              # Always firing Watchdog alert, re-sent every 5 minutes as a
              # heartbeat. michaili-pi notifies when it stops arriving, which
              # catches anything that silences alerting.
              matchers = [''alertname = "Watchdog"''];
              receiver = "heartbeat";
              group_wait = "0s";
              group_interval = "1m";
              repeat_interval = "5m";
            }
          ];
        };
        inhibit_rules = [
          # Mute warnings while a critical alert with the same name & instance fires
          {
            source_matchers = [''severity = "critical"''];
            target_matchers = [''severity = "warning"''];
            equal = ["alertname" "instance"];
          }
          # Mute Filesystem{AlmostFull,FillingUp} while FilesystemFull is already firing
          {
            source_matchers = [''alertname = "FilesystemFull"''];
            target_matchers = [''alertname =~ "FilesystemAlmostFull|FilesystemFillingUp"''];
            equal = ["instance" "mountpoint"];
          }
        ];
        receivers = [
          {
            name = "ntfy";
            webhook_configs = [(ntfyWebhook ntfyTopic // {send_resolved = true;})];
          }
          {
            name = "heartbeat";
            webhook_configs = [(ntfyWebhook ntfyHeartbeatTopic // {send_resolved = false;})];
          }
        ];
      };
    };

    systemd.services.alertmanager.serviceConfig =
      ilib.systemd.loopbackOnly
      // {
        LoadCredential = lib.mkIf (cfg.ntfyTokenFile != null) ["ntfy-token:${cfg.ntfyTokenFile}"];
        SystemCallArchitectures = "native";
        SystemCallErrorNumber = "EPERM";
        UMask = "0077";
      };

    mich.loopbackPolicy.listeners.alertmanager = {
      inherit port;
      allowedServices = ["vmalert"];
    };

    mich.monitoring = {
      # Shares the API's listener, see above
      scrapeTargets.alertmanager = {
        inherit port;
        listener = "alertmanager";
      };

      alerts.meta = {
        Watchdog = {
          expr = "vector(1)";
          severity = "none";
          summary = "Always firing, to check the alerting pipeline works";
        };
        AlertNotificationsFailing = {
          expr = "increase(alertmanager_notifications_failed_total[15m]) > 0";
          summary = "Alertmanager fails to send notifications via {{ $labels.integration }} ({{ $labels.reason }})";
          description = "Check `journalctl -u alertmanager` for the receiver & error. If ntfy rejects them, the heartbeat likely fails too & michaili-pi notifies via ntfy.sh.";
        };
      };
    };
  };
}
