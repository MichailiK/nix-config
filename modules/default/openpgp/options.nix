# Which OpenPGP implementation (GnuPG or Sequoia) a system uses, plus the
# commands other modules should call instead of hardcoding gpg/sq.
{
  config,
  lib,
  pkgs,
  iliPkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.openpgp;
in {
  options.mich.openpgp = {
    implementation = mkOption {
      type = types.nullOr (types.enum ["gnupg" "sequoia-pgp"]);
      default = null;
      description = ''
        The OpenPGP implementation to set up, including OpenPGP card access:

        - `gnupg`: GnuPG, with gpg-agent (and scdaemon) handling the card,
          also for SSH.
        - `sequoia-pgp`: Sequoia's `sq` with its keystore server's
          openpgp-card backend, and openpgp-card-ssh-agent for SSH.

        `null` sets up nothing.
      '';
    };

    decryptCommand = mkOption {
      type = types.listOf types.str;
      readOnly = true;
      description = ''
        argv that decrypts the file given as an additional, last argument to
        stdout with the selected implementation, without status chatter.
        Only defined when an implementation is selected.
      '';
    };

    pinentry = mkOption {
      type = types.package;
      defaultText = lib.literalMD ''
        `pinentry-qt` with Plasma 6, `pinentry-gnome3` with another graphical
        desktop, else `pinentry-tty`
      '';
      description = ''
        The pinentry the `sequoia-pgp` implementation prompts with (sq via
        `SQ_PINENTRY`, openpgp-card-ssh-agent), also for other components
        that should prompt the same way. Only used (and only has a default)
        with `sequoia-pgp`.
      '';
    };

    gitProgram = mkOption {
      type = types.str;
      readOnly = true;
      description = ''
        Program for git's `gpg.openpgp.program`, signing and verifying with
        the selected implementation. Only defined when an implementation is
        selected.
      '';
    };
  };

  config = lib.mkIf (cfg.implementation != null) {
    mich.openpgp = {
      inherit
        (
          {
            gnupg = {
              decryptCommand = [(lib.getExe' pkgs.gnupg "gpg") "--quiet" "--decrypt"];
              gitProgram = lib.getExe' pkgs.gnupg "gpg";
            };
            sequoia-pgp = {
              decryptCommand = [(lib.getExe iliPkgs.sequoia-sq) "--quiet" "decrypt"];
              gitProgram = lib.getExe iliPkgs.git-sq-gpg;
            };
          }
          .${
            cfg.implementation
          }
        )
        decryptCommand
        gitProgram
        ;
    };

    # Every implementation brings its own SSH agent for the card (gpg-agent or
    # openpgp-card-ssh-agent), which GNOME's gcr-ssh-agent would conflict with.
    services.gnome.gcr-ssh-agent.enable = false;
  };
}
