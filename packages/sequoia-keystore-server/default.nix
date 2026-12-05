{
  applyPatches,
  fetchFromGitLab,
  lib,
  openssl,
  rustPlatform,
  pkg-config,
  capnproto,
  pcsclite,
  ...
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "sequoia-keystore-server";
  # The server crate was last released as 0.2.1; the newest tag in the
  # workspace (softkeys/v0.7.3, == main as of writing) carries it together
  # with the openpgp-card backend 0.2.2 (openpgp-card 0.7).
  version = "0.2.1-unstable-2026-10-05";

  src = applyPatches {
    src = fetchFromGitLab {
      owner = "sequoia-pgp";
      repo = "sequoia-keystore";
      rev = "59a24f2885489b7acbfaab8732d9b4b3e2c13bc3"; # softkeys/v0.7.3
      hash = "sha256-Z4hkyTk4oEVKBKrX+d07Acps8v5ReQ1MCRR45PeEUkg=";
    };

    patches = [
      # enable the (opt-in) openpgp-card backend in the server
      # and bump sequoia-openpgp to 2.5.1 (matching sq 1.5.1)
      ./cargo.patch
      # reopen a card whose PC/SC handle went stale (pcscd restarted, card reinserted)
      # instead of failing with `NoService` until the keystore server is restarted
      ./openpgp-card-reopen.patch
    ];
  };

  cargoHash = "sha256-ZQYQijj2v1QK+rmHo6VQIc6PR8TGSfyTRziv9NWFGsk=";

  buildAndTestSubdir = "server";

  # Use OpenSSL instead of Nettle: Nettle has no ML-DSA/ML-KEM, so PQC
  # (RFC 9980) secret key operations in the keystore would fail.
  buildNoDefaultFeatures = true;
  buildFeatures = ["crypto-openssl"];

  nativeBuildInputs = [
    pkg-config
    rustPlatform.bindgenHook
    capnproto
  ];

  buildInputs = [
    openssl
    pcsclite.dev
  ];

  # sq (via sequoia-ipc) execs $PREFIX/libexec/sequoia/sequoia-keystore; if
  # that's missing it silently falls back to an in-process keystore.
  postInstall = ''
    mkdir -p $out/libexec/sequoia
    mv $out/bin/* $out/libexec/sequoia
    rm -r $out/bin
  '';

  # dev-dependencies pin sequoia-openpgp/crypto-nettle, which conflicts with
  # crypto-openssl.
  doCheck = false;
})
