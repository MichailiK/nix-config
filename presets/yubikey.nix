# For nodes that are expected to have a YubiKey attached & should do operations with them.
{
  config,
  pkgs,
  ...
}: {
  environment.systemPackages = [pkgs.yubikey-manager];

  programs.yubikey-touch-detector.enable = config.mich.openpgp.implementation == "gnupg";

  services.pcscd.enable = true;
}
