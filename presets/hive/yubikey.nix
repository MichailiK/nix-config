{
  imports = [
    ../yubikey.nix
  ];

  mich.openpgp.implementation = "sequoia-pgp";

  mich.hive.openpgp = {
    cardIdents = ["0006:25423242"];
    cardPinExpiry = 4 * 60 * 60;
    git.signingKey = "870407F9D274E6BA";
  };

  mich.hive.git = {
    name = "Michaili K";
    email = "git@michaili.dev";
  };
}
