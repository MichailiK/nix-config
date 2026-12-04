{
  config,
  pkgs,
  ilib,
  lib,
  ...
}: {
  services.postgresql = {
    enable = true;
    package = pkgs.postgresql_18;

    # The builtin locale provider doesn't depend on glibc, so glibc updates
    # can't change the collation order (and thus silently corrupt indexes).
    # https://wiki.postgresql.org/wiki/Locale_data_changes
    # https://www.postgresql.org/docs/18/collation.html#COLLATION-MANAGING
    initdbArgs = [
      "--encoding=UTF8"
      "--locale-provider=builtin"
      "--locale=C.UTF-8"
    ];

    settings = {
      shared_buffers = "1GB";
      effective_cache_size = "4GB";
      random_page_cost = 1.1;
      wal_compression = "zstd";
    };
  };

  systemd.services.postgresql-setup.serviceConfig =
    ilib.systemd.hardening
    // {
      PrivateNetwork = true;
      RestrictAddressFamilies = ["AF_UNIX"];
      # Removes the .first_startup marker
      ReadWritePaths = [config.services.postgresql.dataDir];
      UMask = "0077";
    };

  # Peer authentication as the static "postgres-exporter" user
  services.prometheus.exporters.postgres = {
    enable = true;
    listenAddress = "127.0.0.1";
    dataSourceName = "user=postgres-exporter database=postgres host=/run/postgresql sslmode=disable";
    extraFlags = [
      "--collector.stat_archiver" # WAL archiving to pgBackRest
      "--collector.postmaster"
    ];
  };

  systemd.services.prometheus-postgres-exporter = {
    after = ["postgresql.target"];
    serviceConfig =
      ilib.systemd.loopbackOnly
      // {
        ProtectProc = "invisible";
        ProcSubset = "pid";
        SystemCallFilter = ["@system-service" "~@privileged" "~@resources"];
        SystemCallErrorNumber = "EPERM";
      };
  };

  services.postgresql.ensureUsers = [{name = "postgres-exporter";}];
  # pg_monitor gives read access to all statistics views, without being superuser
  systemd.services.postgresql-setup.script = lib.mkAfter ''
    psql -tAc 'GRANT pg_monitor TO "postgres-exporter"'
  '';

  mich.monitoring = {
    scrapeTargets.postgres.port = config.services.prometheus.exporters.postgres.port;

    alerts.postgres = {
      PostgresDown = {
        expr = "pg_up == 0";
        for = "2m";
        severity = "critical";
        summary = "PostgreSQL is down";
      };
      PostgresWalArchivingFailing = {
        expr = "increase(pg_stat_archiver_failed_count[15m]) > 0";
        severity = "critical";
        summary = "WAL archiving to pgBackRest is failing";
        description = "WAL piles up in pg_wal until archiving works again. Check `pgbackrest --stanza=default check`.";
      };
    };

    dashboard.rows.postgresql = let
      i = ilib.monitoring.instance;
      db = ''${i},datname!~"template.*"'';
    in {
      order = 1100;
      title = "PostgreSQL";
      panels = [
        {
          name = "Transactions";
          unit = "ops/sec";
          queries = [
            ["sum by (datname) (rate(pg_stat_database_xact_commit{${db}}[$__rate_interval]))" "{{datname}} commits"]
            ["sum by (datname) (rate(pg_stat_database_xact_rollback{${db}}[$__rate_interval]))" "{{datname}} rollbacks"]
          ];
        }
        {
          name = "Connections";
          queries = [["pg_stat_database_numbackends{${db}}" "{{datname}}"]];
        }
        {
          name = "Database size";
          unit = "bytes";
          queries = [["pg_database_size_bytes{${db}}" "{{datname}}"]];
        }
        {
          name = "WAL archiving";
          unit = "counts/sec";
          queries = [
            ["rate(pg_stat_archiver_archived_count{${i}}[$__rate_interval])" "archived"]
            ["rate(pg_stat_archiver_failed_count{${i}}[$__rate_interval])" "failed"]
          ];
        }
      ];
    };
  };
}
