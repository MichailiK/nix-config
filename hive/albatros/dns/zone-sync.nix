# Generates the zones' files from mich.node.dns.zones (checked with kzonecheck
# when building) & syncs them into Knot with ./zone-sync.py.
#
# Knot keeps the zones only in its journal. Instead of loading a whole zone
# file, zone-sync.py applies only what changed between the file it synced last
# and the current one, so records changed at runtime (knotc, dynamic updates)
# survive deploys & restarts. Knot's own zone file loading would revert them.
{
  config,
  lib,
  pkgs,
  ilib,
  ...
}: let
  cfg = config.mich.node.dns;

  # The NS records' TTL, as long as the delegation's usually is
  nsTtl = 86400;

  fqdn = name: lib.removeSuffix "." name + ".";

  zoneFile = zone: zcfg: let
    inherit (zcfg) soa;
    origin = "$ORIGIN ${fqdn zone}\n$TTL ${toString zcfg.ttl}";
    soaRecord = lib.concatStringsSep " " (map toString [
      "@"
      soa.ttl
      "SOA"
      (fqdn (lib.head cfg.nameservers))
      (fqdn soa.rname)
      1 # serial (Replaced by Knot's serial-policy)
      soa.refresh
      soa.retry
      soa.expire
      soa.minimum
    ]);
  in
    pkgs.runCommand "${zone}.zone" {
      nativeBuildInputs = [config.services.knot.package];
      text = lib.concatLines (
        [origin soaRecord]
        ++ map (ns: "@ ${toString nsTtl} NS ${fqdn ns}") cfg.nameservers
        # The file may change $ORIGIN & $TTL, so they are reset afterwards
        ++ lib.optionals (zcfg.file != null) [(builtins.readFile zcfg.file) origin]
        ++ zcfg.records
      );
      passAsFile = ["text"];
    } ''
      cp "$textPath" zone
      kzonecheck --origin ${lib.escapeShellArg zone} zone
      cp zone "$out"
    '';

  knotZoneSync =
    pkgs.writers.writePython3Bin "knot-zone-sync" {
      libraries = lib.attrValues {inherit (pkgs.python3Packages) dnspython libknot;};
      flakeIgnore = ["E501"];
    }
    (builtins.readFile ./zone-sync.py);
in {
  config = lib.mkIf cfg.enable {
    # Runs whenever Knot (re)starts, & on deploys changing a zone file
    systemd.services.knot-zone-sync = {
      description = "Sync Knot's zones with their zone files";
      wantedBy = ["knot.service"];
      requires = ["knot.service"];
      after = ["knot.service"];
      partOf = ["knot.service"];
      serviceConfig =
        ilib.systemd.hardening
        // {
          Type = "oneshot";
          RemainAfterExit = true;
          User = "knot";
          Group = "knot";
          ExecStart = lib.escapeShellArgs (
            [
              (lib.getExe knotZoneSync)
              "--socket=/run/knot/knot.sock"
              "--libknot=${lib.getLib config.services.knot.package}/lib/libknot.so"
            ]
            ++ lib.mapAttrsToList (zone: zcfg: "${zone}=${zoneFile zone zcfg}") cfg.zones
          );
          StateDirectory = "knot/zone-sync";
          StateDirectoryMode = "0700";
          PrivateNetwork = true;
          RestrictAddressFamilies = ["AF_UNIX"];
          UMask = "0077";
        };
    };
  };
}
