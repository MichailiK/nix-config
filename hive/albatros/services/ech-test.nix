{
  config,
  lib,
  ...
}: let
  inherit (config.networking) domain;
  page = "ech.${domain}";
  test = "test.ech.${domain}";

  csp = directives: ''header Content-Security-Policy "${lib.concatStringsSep "; " ([
        "default-src 'none'"
        "base-uri 'none'"
        "form-action 'none'"
        "style-src 'self'"
        "img-src data:" # Empty favicon (data:,)
      ]
      ++ directives)}"'';
  common = ''
    header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload"
    header X-Robots-Tag "noindex"
    header X-Content-Type-Options "nosniff"
    root * ${./ech-test}
  '';
in {
  services.caddy.virtualHosts = {
    ${page} = {
      logFormat = null;
      extraConfig = ''
        ${common}
        ${csp [
          "frame-ancestors 'none'"
          "script-src 'self'"
          "connect-src https://${test}"
          # Without JavaScript
          "frame-src https://${test}"
        ]}
        header X-Frame-Options "DENY"

        encode
        file_server {
          hide test.html test.json
        }
      '';
    };

    ${test} = {
      logFormat = null;
      extraConfig = ''
        ${common}
        # Cache-Control: the results are per connection
        handle /json {
          header Cache-Control "no-store"
          header Access-Control-Allow-Origin "https://${page}"
          # Would cut the template, not its output
          request_header -Range
          rewrite * /test.json
          templates {
            mime application/json
          }
          file_server
        }
        handle /style.css {
          file_server
        }
        handle {
          # Only the page may embed the result
          ${csp ["frame-ancestors https://${page}"]}
          header Cache-Control "no-store"
          # See /json
          request_header -Range
          rewrite * /test.html
          templates
          file_server
        }
      '';
    };
  };

  mich.monitoring.blackbox.probes = let
    probes = ["https://${page}" "https://${test}"];
  in {
    https_ipv4 = probes;
    https_ipv6 = probes;
  };
}
