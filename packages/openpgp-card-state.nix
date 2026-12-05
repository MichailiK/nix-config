{
  dbus,
  fetchCrate,
  lib,
  pkg-config,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "openpgp-card-state";
  version = "0.4.2";

  src = fetchCrate {
    inherit (finalAttrs) pname version;
    hash = "sha256-M2MsNxqMeNtbCVbgceR6BJA53BLQQEz7UebwRIJ2Vpc=";
  };

  cargoHash = "sha256-DJAcwyCztT2RLcQeT8n00C2pl0l2oCbV7fOAuhIJ5jo=";

  nativeBuildInputs = [pkg-config];
  buildInputs = [dbus];

  meta = {
    description = "Shared User PIN & config storage for OpenPGP card applications";
    homepage = "https://codeberg.org/openpgp-card/state";
    license = with lib.licenses; [mit asl20];
    mainProgram = "openpgp-card-state";
    platforms = lib.platforms.linux;
  };
})
