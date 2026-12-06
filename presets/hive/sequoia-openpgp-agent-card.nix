{
  config,
  pkgs,
  lib,
  iliPkgs,
  ...
}: let
  # OpenPGP card idents (`ssh-add -L` / `oct list`) whose User PIN the
  # openpgp-card-ssh-agent may cache.
  cardIdents = ["0006:25423242"];

  ocs = iliPkgs.openpgp-card-state;
in {
  imports = [
    ../sequoia-openpgp-agent-card.nix
  ];

  # Upstream doesn't drop the cached PIN when the card goes away. So it's
  # implemented here for (Yubico USB devices)
  services.udev.extraRules = ''
    ACTION!="remove", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="1050", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}="openpgp-card-pin-guard@.service"
  '';
  systemd.user.services."openpgp-card-pin-guard@" = {
    description = "Drop cached OpenPGP card PINs when %I disappears";
    bindsTo = ["%i.device"];
    after = ["%i.device"];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = lib.getExe' pkgs.coreutils "true";
      # "-": no cached PIN (NoEntry) isn't a failure
      ExecStop = map (ident: "-${lib.getExe ocs} drop-pin ${ident}") cardIdents;
    };
  };

  systemd.user.tmpfiles.users.${config.mich.hive.defaultUser.name}.rules = let
    # Using the ephemeral backend, the PIN cached in the kernel user keyring
    # for pin_expiry seconds from entry (absolute, not idle)
    file = (pkgs.formats.toml {}).generate "openpgp-card-state-config.toml" {
      pin_expiry = 4 * 60 * 60;
      default_pin_storage = "Ephemeral";
      cards =
        map (ident: {
          inherit ident;
          pin_storage = "Ephemeral";
        })
        cardIdents;
    };
  in [
    "d %h/.config/openpgp-card-state 0700 - - -"
    "L+ %h/.config/openpgp-card-state/config.toml - - - - ${file}"
  ];
}
