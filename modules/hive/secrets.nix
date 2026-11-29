{
  lib,
  config,
  pkgs,
  ...
}: let
  inherit (lib) mkOption types;
  cfg = config.mich.hive.secrets;
in {
  # Secrets assume wire's NixOps(-like) secrets scheme for now.
  options.mich.hive.secrets = {
    present = mkOption {
      type = types.bool;
      description = "Whether secrets are present";
      #readOnly = true;
      default = false;
    };
    toolSupport = mkOption {
      type = types.bool;
      description = "Whether the tool supports secrets";
      default = (config.mich.deployTool or null) == "wire";
      #readOnly = true;
    };
    available = mkOption {
      type = types.bool;
      description = "Whether secrets are available (i.e. secrets are present & the tool supports them)";
      readOnly = true;
    };
    paths = mkOption {
      type = types.attrsOf types.str;
      readOnly = true;
    };
    owner = mkOption {
      type = types.attrsOf types.str;
      default = {};
      description = "User owning a secret, by secret name. Defaults to root.";
    };
    group = mkOption {
      type = types.attrsOf types.str;
      default = {};
      description = "Group owning a secret, by secret name. Defaults to root.";
    };
    permissions = mkOption {
      type = types.attrsOf (types.strMatching "[0-7]{3,4}");
      default = {};
      description = "Octal permissions of a secret, by secret name. Defaults to 0600.";
    };
    allowRemoval = mkOption {
      type = types.bool;
      default = false;
      description = ''
        Allow deploying this secret-less configuration onto a host that
        previously received secrets, clearing the host's marker. Meant for
        intentional, one-off secret removal.
      '';
    };
  };

  config = let
    markerDir = "/var/lib/mich-hive";
    marker = "${markerDir}/secrets-required";
    coreutils = "${pkgs.coreutils}/bin";
  in {
    mich.hive.secrets.available = cfg.present && cfg.toolSupport;

    system.preSwitchChecks.mich-hive-secrets = let
      # Read-only actions must not touch the marker.
      unlessReadOnly = cmds: ''
        case "''${2-}" in
          check|dry-activate) ;;
          *) ${cmds} ;;
        esac
      '';
    in
      if cfg.available
      then
        unlessReadOnly ''
          ${coreutils}/mkdir -p ${markerDir}
          ${coreutils}/touch ${marker}
        ''
      else if cfg.allowRemoval
      then unlessReadOnly "${coreutils}/rm -f ${marker}"
      else ''
        if [ -e ${marker} ]; then
          echo
          echo "This host has secrets (${marker} exists), but this configuration has none."
          echo "Did you deploy from the public nix-config instead of nix-config-private?"
          echo
          echo "If this is intentional, either set mich.hive.secrets.allowRemoval = true or delete ${marker}."
          echo
          exit 1
        fi
      '';
  };
}
