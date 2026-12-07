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
  softkeys = cfg.softkeys.cert != null;
in {
  options.mich.hive.openpgp = {
    cardIdents = mkOption {
      type = types.listOf types.str;
      default = [];
      example = ["0006:12345678"];
      description = ''
        OpenPGP card idents (`ssh-add -L` / `oct list`) whose User PIN
        openpgp-card-ssh-agent may cache (in the kernel user keyring), and drop
        again when a Yubico USB device is unplugged (`openpgp-security-key@`).
        Only used with the `sequoia-pgp` implementation.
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

    softkeys = {
      cert = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF";
        description = ''
          Fingerprint of the certificate whose software (keystore softkeys)
          subkeys get unlocked with an enrolled FIDO2 security key (see
          `sq-softkeys-enroll`) when sq asks for their password
          (`sq-softkeys-pinentry` as `SQ_PINENTRY`), and locked again (by
          restarting the keystore server) when a Yubico USB device is
          unplugged (`openpgp-security-key@`).
          `null` disables this. Only used with the `sequoia-pgp`
          implementation.
        '';
      };

      slotsDirectory = mkOption {
        type = types.str;
        default = "${config.users.users.${user}.home}/.local/share/sq-softkeys";
        defaultText = lib.literalExpression ''"''${home}/.local/share/sq-softkeys"'';
        description = ''
          Directory with the `slot-*.{meta,pgp}` files written by
          `sq-softkeys-enroll`: the subkeys' password, wrapped once per
          enrolled security key.
        '';
      };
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

    selfCert = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF";
      description = ''
        Fingerprint of the user's own certificate, for sq's `encrypt.for-self`
        and `sign.signer-self` in ~/.config/sequoia/sq/config.toml
        `null` leaves sq's config alone. Only used with the `sequoia-pgp` implementation.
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

    (lib.mkIf (implementation == "sequoia-pgp" && (cfg.cardIdents != [] || softkeys)) {
      # One unit per plugged-in (Yubico USB) security device, which locks
      # everything again when it goes away: openpgp-card-state doesn't drop
      # cached card PINs when the card goes away, and sq's keystore has no
      # "lock", so both happen here.
      services.udev.extraRules = ''
        ACTION!="remove", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1050", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="openpgp-security-key@.service"
      '';
      systemd.user.services."openpgp-security-key@" = {
        description = "Lock OpenPGP keys when security key %I is removed";
        bindsTo = ["%i.device"];
        after = ["%i.device"];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          # Nothing to do on plug-in: the software subkeys get unlocked when sq
          # asks for them (sq-softkeys-pinentry, below).
          ExecStart = lib.getExe' pkgs.coreutils "true";
          # ExecStopPost, not ExecStop: also runs if the unit failed.
          ExecStopPost =
            # "-": no cached PIN (NoEntry) isn't a failure
            map (ident: "-${lib.getExe ocs} drop-pin ${ident}") cfg.cardIdents
            # Restarting the keystore drops all keys unlocked in it, card PINs
            # included (also when another enrolled key is still plugged in).
            ++ lib.optional softkeys
            "${lib.getExe' config.systemd.package "systemctl"} --user --no-block restart sequoia-keystore.service"
            # openpgp-card-ssh-agent keeps a stale PC/SC handle after the card
            # (or pcscd) went away and then refuses every request. Since the agent
            # is socket-activated, the next SSH connection starts a fresh one.
            ++ [
              "-${lib.getExe' config.systemd.package "systemctl"} --user --no-block stop openpgp-card-ssh-agent.service"
            ];
        };
      };
    })

    (lib.mkIf (implementation == "sequoia-pgp" && cfg.cardIdents != []) {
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

    (lib.mkIf (implementation == "sequoia-pgp") {
      # Only the hive user needs a long-running keystore.
      # Every account's openpgp-card backend polls pcscd, which rejects
      # users other than the hive user (or rather, anyone who doesnt have an active seat)
      systemd.user.services.sequoia-keystore.unitConfig.ConditionUser = user;
    })

    (lib.mkIf (implementation == "sequoia-pgp" && cfg.selfCert != null) {
      systemd.user.tmpfiles.users.${user}.rules = let
        file = (pkgs.formats.toml {}).generate "sq-config.toml" {
          encrypt.for-self = [cfg.selfCert];
          sign.signer-self = [cfg.selfCert];
          # TODO https://github.com/systemd/systemd/issues/44293
          network.search.use-dane = false;
        };
      in [
        "d %h/.config/sequoia/sq 0700 - - -"
        "L+ %h/.config/sequoia/sq/config.toml - - - - ${file}"
      ];
    })

    (lib.mkIf (implementation == "sequoia-pgp" && softkeys) {
      environment.systemPackages = [
        iliPkgs.sq-softkeys
        (pkgs.writeShellScriptBin "sq-pinentry" ''
          export SQ_SOFTKEYS_CERT=${lib.escapeShellArg cfg.softkeys.cert}
          export SQ_SOFTKEYS_SLOTS=${lib.escapeShellArg cfg.softkeys.slotsDirectory}
          export PINENTRY=${lib.getExe config.mich.openpgp.pinentry}
          exec ${lib.getExe' iliPkgs.sq-softkeys "sq-softkeys-pinentry"}
        '')
      ];

      environment.sessionVariables.SQ_PINENTRY = lib.mkIf config.services.graphical-desktop.enable (
        lib.mkForce "/run/current-system/sw/bin/sq-pinentry"
      );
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
