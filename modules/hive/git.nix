{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.hive.git;
  user = config.mich.hive.defaultUser.name;

  settings =
    lib.recursiveUpdate cfg.settings
    {
      user =
        lib.optionalAttrs (cfg.name != null) {inherit (cfg) name;}
        // lib.optionalAttrs (cfg.email != null) {inherit (cfg) email;};
    };
  # drop the `user` section when neither name nor email nor other user.* is set
  settings' = lib.filterAttrs (_: section: section != {}) settings;
in {
  options.mich.hive.git = {
    name = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "The default user's git `user.name`.";
    };
    email = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "The default user's git `user.email`.";
    };
    settings = mkOption {
      type = types.attrsOf (types.attrsOf types.anything);
      default = {};
      example = {
        commit.gpgSign = true;
        gpg.openpgp.program = "gpg";
      };
      description = ''
        Further git config for the default user, as for
        `lib.generators.toGitINI` (nested attribute sets are subsections).
      '';
    };
  };

  config = lib.mkIf (config.programs.git.enable && settings' != {}) {
    systemd.user.tmpfiles.users.${user}.rules = let
      file = pkgs.writeText "${user}_gitconfig" (lib.generators.toGitINI settings');
    in [
      "L+ %h/.config/git/config - - - - ${file}"
    ];
  };
}
