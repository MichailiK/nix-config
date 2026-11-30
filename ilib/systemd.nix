{...}: {
  # Baseline sandboxing for unprivileged services that need no capabilities,
  # devices, or to see other processes.
  #
  # RemoveIPC is left out, as a unit running as a user shared with
  # other units (e.g. postgres) would remove all of that user's IPC
  # objects when stopped, including the ones of the other units.
  hardening = {
    CapabilityBoundingSet = [""];
    NoNewPrivileges = true;

    ProtectSystem = "strict";
    ProtectHome = true;
    PrivateTmp = true;
    PrivateDevices = true;
    ProtectProc = "invisible";
    ProcSubset = "pid";

    ProtectClock = true;
    ProtectControlGroups = true;
    ProtectHostname = true;
    ProtectKernelLogs = true;
    ProtectKernelModules = true;
    ProtectKernelTunables = true;

    LockPersonality = true;
    MemoryDenyWriteExecute = true;
    RestrictNamespaces = true;
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    SystemCallArchitectures = "native";
    SystemCallFilter = ["@system-service" "~@privileged" "~@resources"];
    SystemCallErrorNumber = "EPERM";
  };
}
