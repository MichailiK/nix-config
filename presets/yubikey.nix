# For nodes that are expected to have a YubiKey attached & should do operations with them.
{pkgs, ...}: {
  environment.systemPackages = [pkgs.yubikey-manager];

  programs.yubikey-touch-detector.enable = true;

  services.pcscd.enable = true;
}
