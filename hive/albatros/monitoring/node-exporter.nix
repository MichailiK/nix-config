# Metrics of the host itself, like resources, filesystems & systemd units
{
  config,
  lib,
  ilib,
  ...
}: let
  # Excludes pseudo & read-only filesystems
  realFs = ''fstype!~"tmpfs|ramfs|squashfs|overlay|nsfs",mountpoint!~"/nix/store"'';
  fsAvailRatio = "(node_filesystem_avail_bytes{${realFs}} / node_filesystem_size_bytes{${realFs}})";
in {
  services.prometheus.exporters.node = {
    enable = true;
    listenAddress = "127.0.0.1";
    enabledCollectors = ["systemd"];
    extraFlags = [
      # Skip device, scope, slice & other noisy units. ([.] instead of "\.",
      # which systemd would unescape in ExecStart)
      "--collector.systemd.unit-include=.+[.](service|socket|timer|mount)"
    ];
  };

  systemd.services.prometheus-node-exporter.serviceConfig =
    ilib.systemd.loopbackOnly
    // {
      SystemCallArchitectures = "native";
      # The timex collector reads the clock's sync state with adjtimex(2),
      # which is part of @privileged. It can't change the clock without
      # CAP_SYS_TIME anyway.
      SystemCallFilter = ["@system-service" "~@privileged" "~@resources" "adjtimex"];
      SystemCallErrorNumber = "EPERM";
      # With ProtectHome=yes, /home is replaced by an empty mount
      ProtectHome = lib.mkForce "read-only";
    };

  mich.monitoring.scrapeTargets.node.port = config.services.prometheus.exporters.node.port;

  mich.monitoring.alerts.node = {
    FilesystemAlmostFull = {
      expr = "${fsAvailRatio} < 0.10";
      for = "10m";
      summary = "{{ $labels.mountpoint }} has {{ $value | humanizePercentage }} space left";
    };
    FilesystemFull = {
      expr = "${fsAvailRatio} < 0.03";
      for = "5m";
      severity = "critical";
      summary = "{{ $labels.mountpoint }} has {{ $value | humanizePercentage }} space left";
    };
    FilesystemFillingUp = {
      expr = "predict_linear(node_filesystem_avail_bytes{${realFs}}[6h], 24 * 3600) < 0 and ${fsAvailRatio} < 0.25";
      for = "1h";
      summary = "{{ $labels.mountpoint }} is predicted to be full within 24 hours";
    };
    MemoryLow = {
      expr = "node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes < 0.10";
      for = "15m";
      summary = "Only {{ $value | humanizePercentage }} of memory is available";
    };
    OomKill = {
      expr = "increase(node_vmstat_oom_kill[15m]) > 0";
      summary = "A process was killed by the kernel's OOM killer";
    };
    CpuSaturated = {
      expr = ''1 - avg without (cpu, mode) (rate(node_cpu_seconds_total{mode="idle"}[5m])) > 0.9'';
      for = "30m";
      summary = "CPU usage has been above 90% for 30 minutes";
    };
    SystemdUnitFailed = {
      expr = ''node_systemd_unit_state{state="failed"} == 1'';
      for = "1m";
      summary = "{{ $labels.name }} failed";
      description = "systemctl status {{ $labels.name }}";
    };
    ClockNotSynchronised = {
      expr = "min_over_time(node_timex_sync_status[5m]) == 0 and node_timex_maxerror_seconds >= 16";
      for = "10m";
      summary = "The clock isn't synchronised";
    };
  };

  mich.monitoring.dashboard.rows.system = let
    i = ilib.monitoring.instance;
  in {
    order = 200;
    title = "System";
    panels = [
      {
        name = "CPU";
        unit = "percent-decimal";
        queries = [[''sum by (mode) (rate(node_cpu_seconds_total{${i},mode!="idle"}[$__rate_interval])) / scalar(count(node_cpu_seconds_total{${i},mode="idle"}))'' "{{mode}}"]];
      }
      {
        name = "Memory";
        unit = "bytes";
        queries = [
          ["node_memory_MemTotal_bytes{${i}} - node_memory_MemAvailable_bytes{${i}}" "used"]
          ["node_memory_Cached_bytes{${i}} + node_memory_Buffers_bytes{${i}}" "cache & buffers"]
          ["node_memory_SwapTotal_bytes{${i}} - node_memory_SwapFree_bytes{${i}}" "swap used"]
          ["node_memory_MemTotal_bytes{${i}}" "total"]
        ];
      }
      {
        name = "Load";
        queries = [
          ["node_load1{${i}}" "1m"]
          ["node_load5{${i}}" "5m"]
          ["node_load15{${i}}" "15m"]
        ];
      }
      {
        name = "Filesystem usage";
        unit = "percent-decimal";
        queries = [["1 - node_filesystem_avail_bytes{${i},${realFs}} / node_filesystem_size_bytes{${i},${realFs}}" "{{mountpoint}}"]];
      }
      {
        name = "Disk I/O";
        unit = "bytes/sec";
        queries = [
          ["sum by (device) (rate(node_disk_read_bytes_total{${i}}[$__rate_interval]))" "{{device}} read"]
          ["sum by (device) (rate(node_disk_written_bytes_total{${i}}[$__rate_interval]))" "{{device}} write"]
        ];
      }
      {
        name = "Network";
        unit = "bytes/sec";
        queries = [
          [''rate(node_network_receive_bytes_total{${i},device!="lo"}[$__rate_interval])'' "{{device}} in"]
          [''rate(node_network_transmit_bytes_total{${i},device!="lo"}[$__rate_interval])'' "{{device}} out"]
        ];
      }
    ];
  };
}
