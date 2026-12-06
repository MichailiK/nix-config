# mich.openpgp.implementation = "sequoia-pgp";
# sq (its keystore server's openpgp-card backend) signs and decrypts,
# openpgp-card-ssh-agent serves SSH.
{
  config,
  lib,
  pkgs,
  iliPkgs,
  ...
}: let
  inherit (config.mich.openpgp) pinentry;
in {
  config = lib.mkIf (config.mich.openpgp.implementation == "sequoia-pgp") {
    # Without a desktop, there's no tty to prompt on from the (background)
    # agent, so pinentry-tty can only serve interactive CLI tools. For SSH,
    # first unlock the card with `ssh-add -s <ident>`, that will prompt in the
    # current tty.
    mich.openpgp.pinentry = lib.mkDefault (
      if config.services.desktopManager.plasma6.enable
      then pkgs.pinentry-qt
      else if config.services.graphical-desktop.enable
      then pkgs.pinentry-gnome3
      else pkgs.pinentry-tty
    );

    environment.systemPackages = [
      # OpenSSL backend (RFC 9980 PQC) + openpgp-card keystore server
      iliPkgs.sequoia-sq
      pkgs.sequoia-sqv
      iliPkgs.openpgp-card-state
      pinentry
    ];

    services.pcscd.enable = true;

    systemd.user.services.sequoia-keystore = {
      description = "Sequoia key store";
      wantedBy = ["default.target"];
      serviceConfig = {
        # sq spawns its own server (`--home <dir> --lib <dir> --ephemeral false
        # --socket 0`) whenever none answers, e.g. before this service is up,
        # while it restarts, or from before this service existed. A
        # standalone server then exits 0 right away (sequoia-ipc's
        # bootstrap() finds the other one), so kill such strays for the
        # default home first, and restart whenever the server exits.
        ExecStartPre = "-${lib.getExe' pkgs.procps "pkill"} --full '^[^ ]*/sequoia-keystore --home %h/[.]local/share/sequoia/keystore --lib [^ ]* --ephemeral [^ ]* --socket 0$$'";
        ExecStart = "${iliPkgs.sequoia-keystore-server}/libexec/sequoia/sequoia-keystore";
        Restart = "always";
        RestartSec = "1s";
      };
    };

    # sq (pinentry.patch) asks for passwords/PINs via this pinentry when there's
    # a graphical session or no terminal
    environment.sessionVariables.SQ_PINENTRY =
      lib.mkIf config.services.graphical-desktop.enable (lib.getExe pinentry);

    mich.programs.openpgp-card-ssh-agent.enable = true;
    # The Ephemeral PIN backend asks via `pinentry` from PATH.
    systemd.user.services.openpgp-card-ssh-agent.path = [pinentry];
  };
}
