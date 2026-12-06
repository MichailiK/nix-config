{
  imports = [
    ../yubikey.nix
  ];

  mich.openpgp.implementation = "sequoia-pgp";

  mich.hive.openpgp = {
    cardIdents = [
      "0006:25423242" # YubiKey 5C NFC
      "0006:16601241" # YubiKey 5 NFC
    ];
    cardPinExpiry = 4 * 60 * 60;
    # OpenPGP v6 (ML-DSA-87+Ed448) software subkeys, unlocked with either
    # YubiKey's FIDO2 slot (~/.local/share/sq-softkeys)
    softkeys.cert = "E63255D655631BA7177CA58577EEAA935631C23C9E7513D11AB7C763E949C65D";
    # the cert, not a subkey: `sq sign --signer` only resolves certificates
    # (and picks the signing subkey, 34FADD11…, itself)
    git.signingKey = "E63255D655631BA7177CA58577EEAA935631C23C9E7513D11AB7C763E949C65D";
    selfCert = "E63255D655631BA7177CA58577EEAA935631C23C9E7513D11AB7C763E949C65D";
  };

  mich.hive.git = {
    name = "Michaili K";
    email = "git@michaili.dev";
  };
}
