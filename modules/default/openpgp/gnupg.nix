# mich.openpgp.implementation = "gnupg";
{
  config,
  lib,
  pkgs,
  ...
}: {
  config = lib.mkIf (config.mich.openpgp.implementation == "gnupg") {
    programs.gnupg.agent = {
      enable = true;
      enableSSHSupport = true;
    };

    services.pcscd.enable = true;
    # scdaemon never reconnects once pcscd restarts (e.g. nixos switch), leaving
    # gpg-agent without the card ("Card removed"). The user gpg-agent can't depend
    # on the system pcscd, so end scdaemon here; gpg-agent respawns it on demand.
    # "-": pkill exits 1 when nothing matched.
    systemd.services.pcscd.serviceConfig.ExecStopPost = [
      "-${pkgs.procps}/bin/pkill -x scdaemon"
    ];

    # not neccessary as scdaemon talks to the card via PC/SC (pcscd)
    hardware.gpgSmartcards.enable = lib.mkDefault false;

    systemd.user.tmpfiles.rules = let
      file = pkgs.writeText "scdaemon.conf" ''
        disable-ccid
        pcsc-shared
      '';
    in [
      "L+ %h/.gnupg/scdaemon.conf - - - - ${file}"
    ];
  };
}
