{
  lib,
  pkgs,
  ilib,
  ...
}: let
  domain = "ntfy.michai.li";
  socket = "/run/ntfy-sh/ntfy.sock";
  httpPort = 2586;
  metricsPort = 9095;

  # Alertmanager webhook payloads -> notifications, with the priority following
  # the alerts' severity. Used with ?template=alertmanager-concise
  templates = pkgs.writeTextDir "alertmanager-concise.yml" ''
    title: |
      {{- if eq .status "resolved" }}✅ {{ else }}🚨 {{ end -}}
      {{ (first .alerts).labels.alertname }}
      {{- with (first .alerts).labels.instance }} on {{ . }}{{ end }}
      {{- if gt (len .alerts) 1 }} (+{{ sub (len .alerts) 1 }}){{ end }}
    priority: |
      {{- if eq .status "resolved" }}2
      {{- else if eq (first .alerts).labels.severity "critical" }}5
      {{- else }}4
      {{- end }}
    message: |
      {{- range $i, $a := .alerts }}
      {{- if $i }}

      {{ end }}
      {{- if eq $a.status "resolved" }}[resolved] {{ end }}
      {{- with $a.annotations.summary }}{{ . }}{{ else }}{{ $a.labels.alertname }}{{ end }}
      {{- with $a.annotations.description }}
      {{ . }}{{ end }}
      {{- end }}
  '';
in {
  services.ntfy-sh = {
    enable = true;
    settings = {
      base-url = "https://${domain}";
      # For Caddy
      listen-unix = socket;
      listen-unix-mode = 432; # 0660
      # For local publishers (Alertmanager)
      listen-http = "127.0.0.1:${toString httpPort}";
      metrics-listen-http = "127.0.0.1:${toString metricsPort}";
      behind-proxy = true;

      auth-default-access = "deny-all";
      enable-login = true;
      require-login = true;
      attachment-cache-dir = "";
      template-dir = "${templates}";
    };
  };

  users.groups.ntfy-sockets = {};
  systemd.services.ntfy-sh.serviceConfig =
    ilib.systemd.hardening
    // {
      Group = "ntfy-sockets";
      AmbientCapabilities = lib.mkForce [""];
      CapabilityBoundingSet = lib.mkForce [""];
      ProtectSystem = lib.mkForce "strict";
      RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
      PrivateUsers = true;
      UMask = "0077";
    };

  systemd.services.caddy.serviceConfig.SupplementaryGroups = ["ntfy-sockets"];
  services.caddy.virtualHosts.${domain}.extraConfig = ''
    header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"
    header X-Content-Type-Options "nosniff"
    header Referrer-Policy "no-referrer"
    header X-Robots-Tag "noindex, nofollow"

    reverse_proxy unix/${socket} {
      # Active health checks, for caddy_reverse_proxy_upstreams_healthy.
      # Without X-Forwarded-For, ntfy would log a warning for every check, as
      # it can't parse a unix socket's remote address.
      health_uri /v1/health
      health_headers {
        X-Forwarded-For 127.0.0.1
      }
    }
  '';

  # Alertmanager publishes over HTTP
  mich.loopbackPolicy.listeners.ntfy = {
    port = httpPort;
    allowedServices = ["alertmanager"];
  };
  mich.monitoring.scrapeTargets.ntfy.port = metricsPort;
}
