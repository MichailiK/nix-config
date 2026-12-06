# KeePassXC utilities for the default user.
# Note that ~/.local/share/ili/{keepassxc-db.kdbx,keepassxc-db-password.gpg}
# will need to be copied from somewhere.
{
  config,
  pkgs,
  iliPkgs,
  ...
}: {
  mich.hive.defaultUser.packages = [
    pkgs.keepassxc
    # The desktop entry runs without a terminal, so decryption has to prompt
    # for the card PIN graphically (gpg-agent's pinentry / sq's SQ_PINENTRY).
    (iliPkgs.keepassxc-ili.override {inherit (config.mich.openpgp) decryptCommand;})
  ];
}
