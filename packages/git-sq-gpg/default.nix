# git gpg.program shim that signs/verifies with sq; see git-sq-gpg.sh.
# Use with `gpg.format = openpgp` and `gpg.openpgp.program = <this>/bin/git-sq-gpg`.
{
  writeShellApplication,
  coreutils,
  gnugrep,
  # this repository's sq: OpenSSL backend (RFC 9980) + openpgp-card keystore
  sequoia-sq,
  ...
}:
writeShellApplication {
  name = "git-sq-gpg";
  runtimeInputs = [sequoia-sq coreutils gnugrep];
  text = builtins.readFile ./git-sq-gpg.sh;
}
