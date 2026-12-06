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
  # Without a desktop, there's no tty to prompt on from the (background) agent,
  # so pinentry-tty can only serve interactive CLI tools. For SSH, first unlock
  # the card with `ssh-add -s <ident>`, that will prompt in the current tty.
  pinentry =
    if config.services.desktopManager.plasma6.enable
    then pkgs.pinentry-qt
    else if config.services.graphical-desktop.enable
    then pkgs.pinentry-gnome3
    else pkgs.pinentry-tty;
in {
  config = lib.mkIf (config.mich.openpgp.implementation == "sequoia-pgp") {
    environment.systemPackages = [
      # OpenSSL backend (RFC 9980 PQC) + openpgp-card keystore server
      iliPkgs.sequoia-sq
      pkgs.sequoia-sqv
      iliPkgs.openpgp-card-state
      pinentry
    ];

    services.pcscd.enable = true;

    # sq (pinentry.patch) asks for passwords/PINs via this pinentry when there's
    # a graphical session or no terminal
    environment.sessionVariables.SQ_PINENTRY =
      lib.mkIf config.services.graphical-desktop.enable (lib.getExe pinentry);

    mich.programs.openpgp-card-ssh-agent.enable = true;
    # The Ephemeral PIN backend asks via `pinentry` from PATH.
    systemd.user.services.openpgp-card-ssh-agent.path = [pinentry];
  };
}
