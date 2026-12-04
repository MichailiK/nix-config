# The overview dashboard in Perses, provisioned from rows of panels
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.monitoring.dashboard;

  panel = types.submodule ({config, ...}: let
    stat = config.kind == "StatChart";
  in {
    options = {
      name = mkOption {type = types.str;};
      kind = mkOption {
        type = types.enum ["TimeSeriesChart" "StatChart"];
        default = "TimeSeriesChart";
        description = "Perses panel plugin. StatCharts show the last value of their (single) query.";
      };
      unit = mkOption {
        type = types.str;
        default = "decimal";
        description = "Perses format unit, e.g. bytes, seconds or percent-decimal.";
      };
      description = mkOption {
        type = types.nullOr types.str;
        default = null;
      };
      queries = mkOption {
        type = types.listOf (types.either types.str (types.addCheck (types.listOf types.str) (q: lib.length q == 2)));
        description = "PromQL queries, each either a string or a [query legend] pair.";
      };
      width = mkOption {
        type = types.ints.between 1 24;
        default =
          if stat
          then 4
          else 8;
        defaultText = "4 for stat charts, 8 otherwise";
        description = "Width in columns, of the 24 of the dashboard.";
      };
      height = mkOption {
        type = types.ints.positive;
        default =
          if stat
          then 3
          else 7;
        defaultText = "3 for stat charts, 7 otherwise";
      };
    };
  });

  row = types.submodule {
    options = {
      order = mkOption {
        type = types.int;
        description = "Position of the row, sorted ascending. Host-wide rows use < 1000, services >= 1000.";
      };
      title = mkOption {type = types.str;};
      open = mkOption {
        type = types.bool;
        default = true;
        description = "Whether the row starts expanded.";
      };
      panels = mkOption {
        type = types.listOf panel;
        description = "Panels, placed left to right & wrapped. All must have the same size.";
      };
    };
  };

  rows = lib.pipe cfg.rows [
    (lib.mapAttrsToList (name: row: row // {inherit name;}))
    (lib.sort (a: b:
      if a.order != b.order
      then a.order < b.order
      else a.name < b.name))
    # IDs referencing the panels in the layouts
    (lib.imap0 (r: row: row // {panels = lib.imap0 (p: panel: panel // {id = "${toString r}_${toString p}";}) row.panels;}))
  ];

  sameSize = row: let
    inherit (lib.head row.panels) width height;
  in
    row.panels == [] || (lib.mod 24 width == 0 && lib.all (p: p.width == width && p.height == height) row.panels);

  query = q: {
    kind = "TimeSeriesQuery";
    spec.plugin = {
      kind = "PrometheusTimeSeriesQuery";
      spec =
        if lib.isList q
        then {
          query = lib.head q;
          seriesNameFormat = lib.last q;
        }
        else {query = q;};
    };
  };

  toPerses = p: {
    kind = "Panel";
    spec = {
      display = {inherit (p) name;} // lib.optionalAttrs (p.description != null) {inherit (p) description;};
      plugin = {
        inherit (p) kind;
        spec =
          if p.kind == "StatChart"
          then {
            calculation = "last-number";
            format = {
              inherit (p) unit;
              decimalPlaces = 1;
            };
          }
          else {
            legend = {
              position = "bottom";
              mode = "list";
            };
            yAxis.format.unit = p.unit;
          };
      };
      queries = map query p.queries;
    };
  };

  # Perses needs explicit positions; with one panel size per row they follow
  # from each panel's index, like Perses' Go SDK does it.
  place = row:
    lib.imap0 (n: p: {
      inherit (p) width height;
      x = lib.mod (n * p.width) 24;
      y = n * p.width / 24 * p.height;
      content."$ref" = "#/spec/panels/${p.id}";
    })
    row.panels;

  project = "infra";

  overview = {
    kind = "Dashboard";
    metadata = {
      name = "overview";
      inherit project;
    };
    spec = {
      display.name = "Overview";
      variables = [
        {
          kind = "ListVariable";
          spec = {
            # See ilib.monitoring.instance
            name = "instance";
            display.name = "Host";
            allowAllValue = false;
            allowMultiple = false;
            plugin = {
              kind = "PrometheusLabelValuesVariable";
              spec = {
                labelName = "instance";
                matchers = ["node_uname_info"];
              };
            };
          };
        }
      ];
      duration = "6h";
      refreshInterval = "1m";
      panels = lib.listToAttrs (lib.concatMap (row: map (p: lib.nameValuePair p.id (toPerses p)) row.panels) rows);
      layouts =
        map (row: {
          kind = "Grid";
          spec = {
            display = {
              inherit (row) title;
              collapse.open = row.open;
            };
            items = place row;
          };
        })
        rows;
    };
  };

  resources = {
    "datasource.json" = {
      kind = "GlobalDatasource";
      metadata.name = "victoriametrics";
      spec = {
        default = true;
        plugin = {
          kind = "PrometheusDatasource";
          spec.proxy = {
            kind = "HTTPProxy";
            spec.url = "http://${config.services.victoriametrics.listenAddress}";
          };
        };
      };
    };
    "project.json" = {
      kind = "Project";
      metadata.name = project;
      spec.display.name = "Infrastructure";
    };
    "dashboard-overview.json" = overview;
  };

  provisioningDir = pkgs.linkFarm "perses-provisioning" (lib.mapAttrs (name: resource: pkgs.writeText name (builtins.toJSON resource)) resources);
in {
  options.mich.monitoring.dashboard.rows = mkOption {
    default = {};
    description = ''
      Rows of the overview dashboard, by name. Queries can select the
      dashboard's host with ilib.monitoring.instance.
    '';
    type = types.attrsOf row;
  };

  config = lib.mkIf (cfg.rows != {}) {
    assertions =
      [
        {
          assertion = config.services.perses.enable;
          message = "mich.monitoring.dashboard: the dashboard is provisioned in Perses, which needs services.perses.enable";
        }
        {
          assertion = config.services.victoriametrics.enable;
          message = "mich.monitoring.dashboard: the dashboard's data source is the local VictoriaMetrics, which needs services.victoriametrics.enable";
        }
      ]
      ++ map (row: {
        assertion = sameSize row;
        message = "mich.monitoring.dashboard.rows.${row.name}: all panels must have the same size, with a width dividing 24";
      })
      rows;

    services.perses.settings.provisioning.folders = ["${provisioningDir}"];
  };
}
