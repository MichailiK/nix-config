# Probes of the blackbox exporter, scraped by VictoriaMetrics
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.monitoring.blackbox;

  probeJob = module: targets: {
    job_name = "blackbox-${module}";
    metrics_path = "/probe";
    params.module = [module];
    static_configs = [{inherit targets;}];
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
  };
in {
  options.mich.monitoring.blackbox = {
    modules = mkOption {
      type = types.attrsOf types.attrs;
      default = {};
      description = "Modules of the blackbox exporter, by name.";
    };
    probes = mkOption {
      type = types.attrsOf (types.listOf types.str);
      default = {};
      example = {https_ipv4 = ["https://example.com"];};
      description = ''
        Targets to probe, by the module probing them. Each module's probes are
        scraped as the job blackbox-<module>.
      '';
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.modules != {}) {
      assertions = [
        {
          assertion = config.services.prometheus.exporters.blackbox.enable;
          message = "mich.monitoring.blackbox.modules: needs services.prometheus.exporters.blackbox.enable";
        }
      ];
      services.prometheus.exporters.blackbox.configFile = (pkgs.formats.yaml {}).generate "blackbox.yml" {inherit (cfg) modules;};
    })
    (lib.mkIf (cfg.probes != {}) {
      assertions = [
        {
          assertion = lib.all (module: cfg.modules ? ${module}) (lib.attrNames cfg.probes);
          message = "mich.monitoring.blackbox.probes: all modules must be defined in mich.monitoring.blackbox.modules";
        }
        {
          assertion = config.services.victoriametrics.enable;
          message = "mich.monitoring.blackbox.probes: probes are scraped by the local VictoriaMetrics, which needs services.victoriametrics.enable";
        }
      ];
      services.victoriametrics.prometheusConfig.scrape_configs = lib.mapAttrsToList probeJob cfg.probes;
    })
  ];
}
