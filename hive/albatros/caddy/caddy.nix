{
  inputs,
  ilib,
  pkgs,
  lib,
  ...
}: let
  metricsPort = 9102;

  # Request metrics of the sites. Caddy counts a request for every handler it
  # passes through, the top-level subroute of each site sees each request once.
  # "_other" is the metrics site.
  siteRequests = ''handler="subroute",host!="_other"'';
in {
  services.caddy = {
    enable = true;
    package = inputs.nix-caddy-withplugins.packages.${pkgs.stdenv.hostPlatform.system}.caddy.withPlugins {
      plugins = [
        # TLS/L4 forwarding (mainly for IRC)
        "github.com/mholt/caddy-l4@v0.1.0"
        # ACME DNS-01 & ECH publication via Knot (./dns.nix)
        "github.com/caddy-dns/rfc2136@v1.0.0"
      ];
      hash = "sha256-uFXIBHW5ydoFL8p83X34bkL0L8OiVd1aSv7Gx8hffAQ=";
    };
    globalConfig = ''
      admin unix//run/caddy/admin.sock
      key_type p384
      metrics {
        per_host
      }
    '';
    virtualHosts = {
      /*
      "s3.michai.li" = {
        extraConfig = ''
          header Strict-Transport-Security max-age=63072000; includeSubDomains; preload

          reverse_proxy unix//run/garage/s3.sock {
            transport http {
              dial_timeout 2s
            }
          }
          handle_errors {
            @502-503 expression `{err.status_code} in [502, 503]`
            handle @502-503 {
              header Content-Type "application/xml"
              respond `<?xml version="1.0" encoding="UTF-8"?><Error><Code>ServiceUnavailable</Code><Message>The service is temporarily unavailable. Please try again later.</Message></Error>` 503
            }
          }
        '';
      };
      */

      "michai.li" = {
        logFormat = null;

        extraConfig = ''
          header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"
          header X-Robots-Tag "noindex"
          header Content-Security-Policy "${lib.join "; " [
            "default-src 'none'"
            "base-uri 'none'"
            "form-action 'none'"
            "frame-ancestors 'none'"
            "style-src 'sha256-2LxHFThVaRB5fFzwSw3EIkCJ10XBZz8Kl60kKm64HDQ='"
            "media-src 'self'"
            "sandbox"
            "upgrade-insecure-requests"
          ]}"
          header X-Content-Type-Options "nosniff"
          header X-Frame-Options "DENY"
          header No-Vary-Search "params"

          root * /srv/http/michai.li
          encode
          file_server
        '';
      };
      "www.michai.li" = {
        logFormat = null;

        extraConfig = ''
          header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"

          redir https://michai.li{uri}
        '';
      };
    };
  };
  systemd.services.caddy.serviceConfig =
    ilib.systemd.hardening
    // {
      RuntimeDirectory = "caddy";
      RuntimeDirectoryMode = "0700";

      # HTTP(S) sockets come from systemd, see ./socket-activation.nix
      SocketBindDeny = "any";
      SocketBindAllow = ["tcp:${toString metricsPort}"];

      RestrictAddressFamilies = ["AF_INET" "AF_INET6" "AF_UNIX"];
      RemoveIPC = true;
      PrivateUsers = true;
      UMask = "0077";
    };

  mich.node.caddy.socketActivation.enable = true;

  services.caddy.extraConfig = ''
    http://127.0.0.1:${toString metricsPort} {
      bind 127.0.0.1
      metrics /metrics
    }
  '';

  mich.monitoring = {
    scrapeTargets.caddy.port = metricsPort;

    alerts.caddy = let
      responses = extra: "sum by (instance, host) (increase(caddy_http_request_duration_seconds_count{${siteRequests}${extra}}[15m]))";
      serverErrors = responses '',code=~"5.."'';
    in {
      CaddyServerErrors = {
        expr = "${serverErrors} / ${responses ""} > 0.05 and ${serverErrors} >= 5";
        for = "5m";
        summary = "{{ $value | humanizePercentage }} of {{ $labels.host }}'s responses in the last 15 minutes were 5xx";
        description = "Check `journalctl -u caddy` & the logs of upstream.";
      };
      CaddyConfigReloadFailed = {
        expr = "caddy_config_last_reload_successful == 0";
        summary = "Caddy failed to load its new configuration";
        description = "Caddy fell back to the previous config. Check `journalctl -u caddy`.";
      };
    };

    dashboard.rows.caddy = let
      i = ilib.monitoring.instance;
      caddyReq = "${i},${siteRequests}";
      caddyRate = by: extra: "sum by (${by}) (rate(caddy_http_request_duration_seconds_count{${caddyReq}${extra}}[$__rate_interval]))";
    in {
      order = 1200;
      title = "Caddy";
      panels = [
        {
          name = "Requests";
          unit = "requests/sec";
          queries = [[(caddyRate "host" "") "{{host}}"]];
        }
        {
          name = "Responses by status";
          unit = "requests/sec";
          queries = [[(caddyRate "code" "") "{{code}}"]];
        }
        {
          name = "Server errors (5xx)";
          unit = "percent-decimal";
          description = "Share of responses with a 5xx status";
          queries = [
            # "or 0 * ..." shows 0 instead of nothing while there are no 5xx responses
            ["(${caddyRate "host" '',code=~"5.."''} or 0 * ${caddyRate "host" ""}) / ${caddyRate "host" ""}" "{{host}}"]
          ];
        }
        {
          name = "Response time (p95)";
          unit = "seconds";
          queries = [["histogram_quantile(0.95, sum by (host, le) (rate(caddy_http_request_duration_seconds_bucket{${caddyReq}}[$__rate_interval])))" "{{host}}"]];
        }
        {
          name = "Response traffic";
          unit = "bytes/sec";
          queries = [["sum by (host) (rate(caddy_http_response_size_bytes_sum{${caddyReq}}[$__rate_interval]))" "{{host}}"]];
        }
        {
          name = "Requests in flight";
          queries = [["sum by (host) (caddy_http_requests_in_flight{${caddyReq}})" "{{host}}"]];
        }
        {
          name = "Healthy upstreams";
          description = "1 if Caddy's health checks consider the reverse proxy upstream healthy. Upstreams without health checks (all but ntfy) are always 1";
          queries = [["caddy_reverse_proxy_upstreams_healthy{${i}}" "{{upstream}}"]];
        }
      ];
    };
  };

  networking.firewall.allowedTCPPorts = [
    80
    443
  ];
  networking.firewall.allowedUDPPorts = [443];
}
