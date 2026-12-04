{
  config,
  lib,
  ...
}: let
  inherit (lib) mkOption types;
in {
  options.mich.node.dns = {
    enable = mkOption {
      type = types.bool;
      default = config.mich.hive.secrets.paths ? "knot-transfer-tsig.conf";
      defaultText = "whether the secret `knot-transfer-tsig.conf` exists";
      description = "Whether to run Knot as hidden primary.";
    };

    zones = mkOption {
      default = {};
      description = "Zones Knot serves, by zone name.";
      type = types.attrsOf (types.submodule ({name, ...}: {
        options = {
          records = mkOption {
            type = types.listOf types.str;
            default = [];
            example = ["www CNAME example.org." "@ 300 A 192.0.2.1"];
            description = "Records in zone file syntax, relative to the zone.";
          };
          file = mkOption {
            type = types.nullOr types.path;
            default = null;
            description = "Zone file with further records, like `records`.";
          };
          dnssecKeys = mkOption {
            type = types.nonEmptyListOf (types.submodule {
              options = {
                secret = mkOption {
                  type = types.str;
                  description = "Name of the secret containing the private key (PEM).";
                };
                algorithm = mkOption {
                  type = types.enum ["ecdsap256sha256" "ecdsap384sha384"];
                  default = "ecdsap256sha256";
                };
                timers = mkOption {
                  type = types.attrsOf (types.strMatching "[0-9]{14}");
                  default = {
                    publish = "20260101000000";
                    ready = "20260101000000";
                    active = "20260101000000";
                  };
                  example = {
                    pre_active = "20261203120000";
                    publish = "20261205120000";
                    ready = "20261205120000";
                    active = "20261205120000";
                  };
                  description = ''
                    Timestamps (UTC, YYYYMMDDhhmmss) at which Knot moves the key to the
                    states described in Knot's documentation
                  '';
                };
              };
            });
            default = [{secret = "dnssec-${name}.pem";}];
            description = "Keys (CSKs) signing the zone. Several are used at once while rolling over.";
          };
          ttl = mkOption {
            type = types.ints.unsigned;
            default = 3600;
            description = "Default TTL of the records.";
          };
          soa = {
            rname = mkOption {
              type = types.str;
              default = "hostmaster.${name}";
              description = "Mailbox of the zone's administrator, in domain name form.";
            };
            ttl = mkOption {
              type = types.ints.unsigned;
              default = 86400;
            };
            refresh = mkOption {
              type = types.ints.unsigned;
              default = 3600;
              description = "How often secondaries check for changes, if NOTIFYs don't arrive.";
            };
            retry = mkOption {
              type = types.ints.unsigned;
              default = 600;
            };
            expire = mkOption {
              type = types.ints.unsigned;
              default = 1209600;
              description = "How long secondaries serve the zone without reaching Knot.";
            };
            minimum = mkOption {
              type = types.ints.unsigned;
              default = 300;
              description = "TTL of negative answers, kept short for ACME challenges & the like.";
            };
          };
        };
      }));
    };

    nameservers = mkOption {
      type = types.nonEmptyListOf types.str;
      default = ["ns.inwx.de" "ns2.inwx.de" "ns3.inwx.eu"];
      description = ''
        Secondary nameservers serving the zones publicly (i.e. the zones' NS
        records). The first one is used as the SOA's MNAME by default.
      '';
    };

    transferKeyName = mkOption {
      type = types.str;
      description = "Full name of the TSIG key shared with the secondaries.";
    };

    listenAddress = mkOption {
      type = types.str;
      # Only the public address used by INWX. A wildcard listener would conflict
      # with systemd-resolved's stub listeners (127.0.0.53 & 127.0.0.54).
      default = "176.116.18.151";
      description = "Address Knot listens on.";
    };
  };
}
