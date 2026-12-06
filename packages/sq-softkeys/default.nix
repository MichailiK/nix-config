# Software OpenPGP (sub)keys whose password is unlocked with a FIDO2 security
# key: a random secret S is the keys' password, and every enrolled security key
# holds its own copy of S, encrypted under that key's hmac-secret ("slot").
#
# - sq-softkeys-enroll: enroll the plugged-in security key
# - sq-softkeys-unlock: unwrap S and unlock the keys in the running keystore
# - sq-softkeys-pinentry: pinentry for sq ($SQ_PINENTRY) that answers the
#   keys' password prompts by unwrapping S, and passes everything else on
{
  symlinkJoin,
  writeShellApplication,
  coreutils,
  diffutils,
  findutils,
  gnugrep,
  gnused,
  util-linux,
  libfido2,
  libnotify,
  # this repository's sq and its touch notifier
  sequoia-sq,
  sequoia-keystore-server,
  ...
}: let
  # common.sh: slot lookup, FIDO2 unwrap, pinentry client, locking
  withCommon = name: file:
    writeShellApplication {
      inherit name;
      runtimeInputs = [
        sequoia-sq
        sequoia-keystore-server.touchNotify
        coreutils
        findutils
        gnugrep
        gnused
        util-linux
        libfido2
        libnotify
      ];
      text = builtins.readFile ./common.sh + builtins.readFile file;
    };
in
  symlinkJoin {
    name = "sq-softkeys";
    paths = [
      (writeShellApplication {
        name = "sq-softkeys-enroll";
        runtimeInputs = [sequoia-sq coreutils diffutils gnused libfido2];
        text = builtins.readFile ./enroll.sh;
      })
      (withCommon "sq-softkeys-unlock" ./unlock.sh)
      (withCommon "sq-softkeys-pinentry" ./pinentry.sh)
    ];
  }
