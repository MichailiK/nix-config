# Sequoia (sq + its keystore server's openpgp-card backend) and
# openpgp-card-ssh-agent talking to the OpenPGP card, without GnuPG.
{
  config,
  lib,
  pkgs,
  iliPkgs,
  ...
}: let
  ocs = iliPkgs.openpgp-card-state;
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
  environment.systemPackages = builtins.attrValues {
    inherit (pkgs) sequoia-sqv;
    # OpenSSL backend (RFC 9980 PQC) + openpgp-card keystore server
    inherit (iliPkgs) sequoia-sq;
    inherit ocs pinentry;
  };

  services.pcscd.enable = true;

  # sq (pinentry.patch) asks for passwords/PINs via this pinentry when there's
  # a graphical session or no terminal
  environment.sessionVariables.SQ_PINENTRY =
    lib.mkIf config.services.graphical-desktop.enable (lib.getExe pinentry);

  mich.programs.openpgp-card-ssh-agent.enable = true;
  # The Ephemeral PIN backend asks via `pinentry` from PATH.
  systemd.user.services.openpgp-card-ssh-agent.path = [pinentry];

  # conflicts with other ssh agents
  services.gnome.gcr-ssh-agent.enable = false;
}
