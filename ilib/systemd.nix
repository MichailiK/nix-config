{lib, ...}: {
  # Baseline sandboxing for unprivileged services that need no capabilities,
  # devices, or to see other processes.
  #
  # RemoveIPC is left out, as a unit running as a user shared with
  # other units (e.g. postgres) would remove all of that user's IPC
  # objects when stopped, including the ones of the other units.
  #
  # NOTE: DO NOT MAKE THIS SERVICE CONFIG TEMPLATE STRICTER, UNLESS YOU'RE
  # WILLING TO THOROUGHLY TEST EVERY SERVICE THAT USES THIS TEMPLATE.
  hardening = lib.mapAttrs (_: lib.mkOverride 900) {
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

  # Restricts a service's IP traffic to this host, for services that only ever
  # talk to (or are talked to from) other services on it. Unix sockets aren't
  # affected.
  loopbackOnly = {
    IPAddressAllow = "localhost";
    IPAddressDeny = "any";
  };
}
