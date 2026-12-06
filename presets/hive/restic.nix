# Restic utilities for the default user
# Note that ~/.config/rclone/rclone.config will need to be copied from somewhere,
# As well as the ~/.local/share/ili/restic_secret.gpg
{
  config,
  lib,
  pkgs,
  ...
}: let
  decrypt = lib.escapeShellArgs config.mich.openpgp.decryptCommand;
in {
  environment.systemPackages = builtins.attrValues {
    inherit
      (pkgs)
      restic
      rclone
      ;
  };
  mich.hive.defaultUser.packages = [
    (pkgs.writeShellScriptBin "restic-proton" ''
      RESTIC_REPOSITORY="rclone:proton:/restic/archive" \
      RESTIC_PASSWORD_COMMAND="${decrypt} ~/.local/share/ili/restic_secret.gpg" \
      RCLONE_PASSWORD_COMMAND="${decrypt} ~/.local/share/ili/rclone_secret.gpg" \
      exec "${lib.getExe pkgs.restic}" "$@"
    '')
  ];
}
