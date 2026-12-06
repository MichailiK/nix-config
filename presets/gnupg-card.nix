{
  config,
  pkgs,
  iliPkgs,
  ...
}: {
  environment.systemPackages = [pkgs.gnupg];

  # gpg shim for
  programs.gnupg.package = iliPkgs.gpg-sequoia-chameleon;

  services.pcscd.enable = true;
  # scdaemon never reconnects once pcscd restarts (e.g. nixos switch), leaving
  # gpg-agent without the card ("Card removed"). The user gpg-agent can't depend
  # on the system pcscd, so end scdaemon here; gpg-agent respawns it on demand.
  # "-": pkill exits 1 when nothing matched.
  systemd.services.pcscd.serviceConfig.ExecStopPost = [
    "-${pkgs.procps}/bin/pkill -u ${config.mich.hive.defaultUser.name} -x scdaemon"
  ];

  # not neccessary as gpg-agent would be interacting with the card via PCSC
  hardware.gpgSmartcards.enable = false;

  programs.gnupg.agent = {
    enable = true;
    # SSH is served by openpgp-card-ssh-agent
    enableSSHSupport = false;
  };

  systemd.user.tmpfiles.users.${config.mich.hive.defaultUser.name}.rules = let
    file = pkgs.writeText "${config.mich.hive.defaultUser.name}_scdaemon.conf" ''
      disable-ccid
      pcsc-shared
    '';
  in [
    "L+ %h/.gnupg/scdaemon.conf - - - - ${file}"
  ];
}
