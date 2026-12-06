{
  config,
  lib,
  pkgs,
  iliPkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.hive.openpgp;
  inherit (config.mich.openpgp) implementation;
  user = config.mich.hive.defaultUser.name;
  ocs = iliPkgs.openpgp-card-state;
in {
  options.mich.hive.openpgp = {
    cardIdents = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["0006:12345678"];
      description = ''
        OpenPGP card idents (`ssh-add -L` / `oct list`) whose User PIN
        openpgp-card-ssh-agent may cache (in the kernel user keyring), and drop
        again when a Yubico USB device is unplugged. Only used with the
        `sequoia-pgp` implementation.
      '';
    };

    cardPinExpiry = mkOption {
      type = types.nullOr types.ints.positive;
      default = null;
      example = 4 * 60 * 60;
      description = ''
        Seconds a cached card PIN stays valid, counted from entry (absolute,
        not idle). `null` keeps openpgp-card-state's default (60 seconds).
      '';
    };

    git.signingKey = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "0123456789ABCDEF";
      description = ''
        Key (ID or fingerprint) to sign git commits and tags with, via the
        selected mich.openpgp.implementation. `null` leaves signing off.
      '';
    };
  };

  config = lib.mkMerge [
    {
      assertions = [
        {
          assertion = cfg.git.signingKey == null || implementation != null;
          message = "mich.hive.openpgp.git.signingKey needs mich.openpgp.implementation to be set";
        }
      ];
    }

    (lib.mkIf (implementation == "sequoia-pgp" && cfg.cardIdents != []) {
      # Upstream doesn't drop the cached PIN when the card goes away. So it's
      # implemented here (for Yubico USB devices)
      services.udev.extraRules = ''
        ACTION!="remove", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1050", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}="openpgp-card-pin-guard@.service"
      '';
      systemd.user.services."openpgp-card-pin-guard@" = {
        description = "Drop cached OpenPGP card PINs when %I disappears";
        bindsTo = ["%i.device"];
        after = ["%i.device"];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = lib.getExe' pkgs.coreutils "true";
          # "-": no cached PIN (NoEntry) isn't a failure
          ExecStop = map (ident: "-${lib.getExe ocs} drop-pin ${ident}") cfg.cardIdents;
        };
      };

      systemd.user.tmpfiles.users.${user}.rules = let
        file = (pkgs.formats.toml {}).generate "openpgp-card-state-config.toml" (
          lib.optionalAttrs (cfg.cardPinExpiry != null) {pin_expiry = cfg.cardPinExpiry;}
          // {
            default_pin_storage = "Ephemeral";
            cards =
              map (ident: {
                inherit ident;
                pin_storage = "Ephemeral";
              })
              cfg.cardIdents;
          }
        );
      in [
        "d %h/.config/openpgp-card-state 0700 - - -"
        "L+ %h/.config/openpgp-card-state/config.toml - - - - ${file}"
      ];
    })

    (lib.mkIf (cfg.git.signingKey != null && implementation != null) {
      mich.hive.git.settings = {
        commit.gpgSign = true;
        tag.gpgSign = true;
        gpg.format = "openpgp";
        gpg.openpgp.program = config.mich.openpgp.gitProgram;
        user.signingKey = cfg.git.signingKey;
      };
    })
  ];
}
