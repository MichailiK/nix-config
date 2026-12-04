{
  config,
  lib,
  ...
}: let
  inherit (config.services.caddy) logDir;
in {
  options.services.caddy.virtualHosts = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule ({config, ...}: {
      config.logFormat = lib.mkDefault ''
        output file ${logDir}/access-${lib.replaceStrings ["/" " " "*"] ["_" "_" "wildcard"] config.hostName}.log {
          roll_at 00:00
          roll_keep_for 14d
        }
      '';
    }));
  };
}
