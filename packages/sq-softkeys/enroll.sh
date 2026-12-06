# sq-softkeys-enroll [--rp RP] SECRET_FILE SLOTS_DIR NAME
#
# Creates a FIDO2 credential on the only plugged-in security key and stores
# SECRET_FILE (S, the software keys' password, used verbatim, so no trailing
# newline) in SLOTS_DIR as slot NAME (e.g. the key's serial):
# - slot-NAME.meta: rp=, credid=, salt= (base64; useless without the key)
# - slot-NAME.pgp:  S, encrypted with the key's hmac-secret output as password
#
# Asks for the FIDO2 PIN and a touch three times: to create the credential, to
# derive the slot's password, and to check it with a fresh request.

usage() {
  echo "usage: sq-softkeys-enroll [--rp RP] SECRET_FILE SLOTS_DIR NAME" >&2
  exit 1
}

rp=openpgp-softkeys
if [ "${1:-}" = --rp ]; then
  rp=${2:?}
  shift 2
fi
[ $# = 3 ] || usage
secret=$1 slots=$2 name=$3

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

b64rand() { head -c32 /dev/urandom | base64 -w0; }

# hmac-secret output for CREDID SALT on DEV; libfido2 prompts for the PIN on the
# terminal. Always with PIN (UV): the output differs with and without UV.
hmac_secret() {
  printf '%s\n%s\n%s\n%s\n' "$(b64rand)" "$rp" "$1" "$2" >"$tmp/assert.in"
  echo ">> FIDO2 PIN, then touch the key" >&2
  fido2-assert -G -h -v -i "$tmp/assert.in" "$3" >"$tmp/assert.out"
  local h
  h=$(tail -n1 "$tmp/assert.out")
  if [ "$(printf '%s' "$h" | base64 -d 2>/dev/null | wc -c)" != 32 ]; then
    echo "unexpected fido2-assert output" >&2
    return 1
  fi
  printf '%s' "$h"
}

[ -f "$secret" ] || usage
if [ -e "$slots/slot-$name.meta" ] || [ -e "$slots/slot-$name.pgp" ]; then
  echo "slot $name already exists in $slots" >&2
  exit 1
fi

mapfile -t devs < <(fido2-token -L | cut -d: -f1)
if [ "${#devs[@]}" != 1 ]; then
  echo "need exactly one FIDO2 device, found: ${devs[*]:-none}" >&2
  exit 1
fi
dev=${devs[0]}

echo "== creating a FIDO2 credential (RP $rp) on $dev" >&2
# -t pin=true, not -v: fido2-cred's -v sends CTAP's "uv" option, which keys
# without built-in UV (PIN only) reject with FIDO_ERR_UNSUPPORTED_OPTION.
echo ">> FIDO2 PIN, then touch the key" >&2
printf '%s\n%s\n%s\n%s\n' "$(b64rand)" "$rp" "softkeys-$name" "$(b64rand)" >"$tmp/cred.in"
fido2-cred -M -h -t pin=true -i "$tmp/cred.in" -o "$tmp/cred.out" "$dev"
credid=$(sed -n 5p "$tmp/cred.out")
salt=$(b64rand)

echo "== deriving the slot password" >&2
h=$(hmac_secret "$credid" "$salt" "$dev")
sq --batch encrypt --without-signature --with-password-file <(printf '%s' "$h") \
  --output "$tmp/slot.pgp" "$secret" 2>/dev/null

echo "== checking the slot with a fresh request" >&2
h=$(hmac_secret "$credid" "$salt" "$dev")
sq --batch --password-file <(printf '%s' "$h") decrypt --output "$tmp/check" \
  "$tmp/slot.pgp" 2>/dev/null
if ! cmp -s "$tmp/check" "$secret"; then
  echo "check failed, not saving the slot" >&2
  exit 1
fi

mkdir -p "$slots"
printf 'rp=%s\ncredid=%s\nsalt=%s\n' "$rp" "$credid" "$salt" >"$slots/slot-$name.meta"
cp "$tmp/slot.pgp" "$slots/slot-$name.pgp"
echo "enrolled slot $name in $slots" >&2
