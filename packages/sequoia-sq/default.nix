{
  lib,
  pkgs,
  sequoia-keystore-server,
  ...
}:
pkgs.sequoia-sq.overrideAttrs (final: prev: {
  version = "1.5.1";

  src = pkgs.applyPatches {
    src = pkgs.fetchFromGitLab {
      owner = "sequoia-pgp";
      repo = "sequoia-sq";
      tag = "sequoia-sq/v${final.version}";
      hash = "sha256-HZQ3/VOuDqwknlyV/hLuQOnEdUtGgx5EnpSxl8UczzE=";
    };
    patches = [
      # enable sequoia-keystore's openpgp-card backend
      # and bump sequoia-openpgp to 2.5.1
      ./cargo.patch
      # ask for passwords/PINs via the pinentry program named by $SQ_PINENTRY
      # (if there's a graphical session or no terminal) instead of the terminal
      ./pinentry.patch
      # when signing, only try cached passwords (--password-file) on softkeys,
      # not on e.g. OpenPGP cards where each wrong password burns a PIN retry
      # (decrypt.rs already does this)
      ./signer-no-cached-passwords-on-cards.patch
    ];
  };

  cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
    inherit (final) src;
    name = "${final.pname}-${final.version}";
    hash = "sha256-gIkb9AptuOc5A+PC7ayts7oFFbtjZgpvMZxdTOpIqCI=";
  };

  env =
    (prev.env or {})
    # Where sq looks for the external keystore server
    # ($PREFIX/libexec/sequoia/sequoia-keystore).
    // {PREFIX = sequoia-keystore-server.outPath;};

  # OpenSSL instead of Nettle, for RFC 9980 (ML-DSA/ML-KEM/SLH-DSA).
  # overrideAttrs bypasses buildRustPackage's buildFeatures handling, so set
  # the hook's variables directly.
  cargoBuildNoDefaultFeatures = true;
  cargoBuildFeatures = ["crypto-openssl" "dane-client"];

  buildInputs =
    (lib.remove pkgs.nettle (prev.buildInputs or []))
    ++ [
      pkgs.pcsclite.dev
      pkgs.aws-lc
    ];

  # dev-dependencies pin sequoia-openpgp/crypto-nettle, which conflicts with
  # crypto-openssl.
  doCheck = false;
})
