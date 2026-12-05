{
  dbus,
  fetchCrate,
  lib,
  pcsclite,
  pkg-config,
  rustPlatform,
  ...
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "openpgp-card-ssh-agent";
  version = "0.3.9";

  src = fetchCrate {
    inherit (finalAttrs) pname version;
    hash = "sha256-ahR7OLwXpj+yCZ7LlDHcYfuJIprZPJGHfU7EXH9Qu8g=";
  };

  cargoHash = "sha256-5DnGZqmrghBn4e5J6JYu01fUBsZXFBz5dGOQkUWWmMc=";

  nativeBuildInputs = [pkg-config];
  buildInputs = [dbus pcsclite];

  meta = {
    description = "ssh-agent backed by OpenPGP card authentication keys";
    homepage = "https://codeberg.org/openpgp-card/ssh-agent";
    license = with lib.licenses; [mit asl20];
    mainProgram = "openpgp-card-ssh-agent";
    platforms = lib.platforms.linux;
  };
})
