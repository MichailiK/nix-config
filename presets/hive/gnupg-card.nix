# GnuPG card setup for the default user: git signs commits/tags through the
# `gpg` shim, i.e. gpg-agent.
{
  config,
  pkgs,
  lib,
  ...
}: {
  imports = [
    ../gnupg-card.nix
  ];

  systemd.user.tmpfiles.users.${config.mich.hive.defaultUser.name}.rules = lib.mkIf config.programs.git.enable (
    let
      file = pkgs.writeText "${config.mich.hive.defaultUser.name}_gitconfig" ''
        [commit]
        gpgSign = true

        [gpg]
        format = "openpgp"

        [gpg "openpgp"]
        program = "${lib.getExe config.programs.gnupg.package}"

        [tag]
        gpgSign = true

        [user]
        email = "git@michaili.dev"
        name = "Michaili K"
        signingKey = "870407F9D274E6BA"

      '';
    in [
      "L+ %h/.config/git/config - - - - ${file}"
    ]
  );
}
