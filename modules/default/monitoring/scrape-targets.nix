# Local services VictoriaMetrics scrapes
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.monitoring.scrapeTargets;
in {
  options.mich.monitoring.scrapeTargets = mkOption {
    default = {};
    example = {node.port = 9100;};
    description = "Services serving metrics on 127.0.0.1 for VictoriaMetrics to scrape, by job name.";
    type = types.attrsOf (types.submodule ({name, ...}: {
      options = {
        port = mkOption {
          type = types.port;
          description = "Port the metrics are served on, on 127.0.0.1.";
        };
        listener = mkOption {
          type = types.str;
          default = "${name}-metrics";
          defaultText = lib.literalExpression ''"''${name}-metrics"'';
          description = ''
            The mich.loopbackPolicy listener letting VictoriaMetrics connect.
            As listeners can't share a port, set it to the service's own listener
            if it serves its metrics on the same port as its API.
          '';
        };
      };
    }));
  };

  config = lib.mkIf (cfg != {}) {
    assertions = [
      {
        assertion = config.services.victoriametrics.enable;
        message = "mich.monitoring.scrapeTargets: the targets are scraped by the local VictoriaMetrics, which needs services.victoriametrics.enable";
      }
    ];

    services.victoriametrics.prometheusConfig.scrape_configs =
      lib.mapAttrsToList (job: target: {
        job_name = job;
        static_configs = [
          {
            targets = ["127.0.0.1:${toString target.port}"];
            labels.instance = config.networking.hostName;
          }
        ];
      })
      cfg;

    mich.loopbackPolicy.listeners = lib.mapAttrs' (_: target:
      lib.nameValuePair target.listener {
        inherit (target) port;
        allowedServices = ["victoriametrics"];
      })
    cfg;
  };
}
