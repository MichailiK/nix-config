# Alerting rules, evaluated by vmalert
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.monitoring.alerts;

  rule = {
    options = {
      expr = mkOption {
        type = types.str;
        description = "PromQL expression, firing for each series it returns.";
      };
      for = mkOption {
        type = types.str;
        default = "0s";
        description = "How long the expression has to return a series before the alert fires.";
      };
      severity = mkOption {
        type = types.enum ["none" "warning" "critical"];
        default = "warning";
      };
      summary = mkOption {
        type = types.str;
        description = "The notification's message. May use Go templating ({{ $labels.x }}, {{ $value }}).";
      };
      description = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Further details, e.g. where to look first.";
      };
    };
  };

  toVmalert = alert: r: {
    inherit alert;
    inherit (r) expr for;
    labels.severity = r.severity;
    annotations = {inherit (r) summary;} // lib.optionalAttrs (r.description != null) {inherit (r) description;};
  };
in {
  options.mich.monitoring.alerts = mkOption {
    default = {};
    example = lib.literalExpression ''
      {
        postgres.PostgresDown = {
          expr = "pg_up == 0";
          for = "2m";
          severity = "critical";
          summary = "PostgreSQL is down";
        };
      }
    '';
    description = ''
      Alerting rules, by group & alert name. Any module can add alerts to a
      group, or change a single field of an alert defined elsewhere.
    '';
    type = types.attrsOf (types.attrsOf (types.submodule rule));
  };

  config = lib.mkIf (cfg != {}) {
    assertions = [
      {
        assertion = config.services.vmalert.instances."".enable;
        message = ''mich.monitoring.alerts: the rules are evaluated by vmalert, which needs services.vmalert.instances."".enable'';
      }
    ];

    services.vmalert.instances."".rules.groups =
      lib.mapAttrsToList (name: alerts: {
        inherit name;
        rules = lib.mapAttrsToList toVmalert alerts;
      })
      cfg;
  };
}
