# sq-softkeys-unlock CERT SLOTS_DIR [USB_DEVICE_SYSFS_PATH]
#
# Unlocks CERT's software subkeys (signing and encryption) in the running
# keystore server with the password S stored in SLOTS_DIR (see
# sq-softkeys-enroll): finds the plugged-in security key's slot without user
# interaction, asks for its FIDO2 PIN via $PINENTRY (default: pinentry), waits
# for a touch, unwraps S and unlocks the keys by signing and decrypting a
# throwaway message (sq has no `key unlock`). The keys stay unlocked until the
# keystore server exits.
#
# With USB_DEVICE_SYSFS_PATH, only FIDO2 devices below it are considered.
# Exits 0 without doing anything if the keys are already unlocked, no
# enrolled security key is plugged in, or the PIN prompt is cancelled.

if [ $# -lt 2 ] || [ $# -gt 3 ]; then
  echo "usage: sq-softkeys-unlock CERT SLOTS_DIR [USB_DEVICE_SYSFS_PATH]" >&2
  exit 1
fi
cert=$1 slots=$2 usb=${3:-}
pinentry=${PINENTRY:-pinentry}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

b64rand() { head -c32 /dev/urandom | base64 -w0; }
notify() { notify-send --app-name=Sequoia --icon=dialog-password "$@" 2>/dev/null || true; }

# sq_with SECRET ARGS...: sq --batch, with SECRET (if non-empty) as the only
# cached password. A fresh pipe per call, so the secret never touches disk.
sq_with() {
  local secret=$1
  shift
  if [ -n "$secret" ]; then
    sq --batch --password-file <(printf '%s' "$secret") "$@"
  else
    sq --batch "$@"
  fi
}

echo sq-softkeys-unlock >"$tmp/msg"
has_enc=false
if sq --batch encrypt --for "$cert" --without-signature \
  --output "$tmp/canary.pgp" "$tmp/msg" 2>/dev/null; then
  has_enc=true
fi

# unlocked [SECRET]: whether CERT's keys can sign and decrypt (unlocking them
# with SECRET on the way)
unlocked() {
  sq_with "${1:-}" sign --signer "$cert" --message --output - "$tmp/msg" \
    >/dev/null 2>&1 || return 1
  if $has_enc; then
    sq_with "${1:-}" decrypt --output - "$tmp/canary.pgp" >/dev/null 2>&1 || return 1
  fi
}

if unlocked; then
  echo "keys of $cert are already unlocked" >&2
  exit 0
fi

# FIDO2 devices (below $usb, if given; its hidraw node may appear a moment
# after the USB device)
fido_devs() {
  local all
  all=$(fido2-token -L 2>/dev/null | cut -d: -f1)
  if [ -z "$usb" ]; then
    printf '%s\n' "$all"
    return
  fi
  local h
  while IFS= read -r h; do
    if [[ $'\n'$all$'\n' == *$'\n'"/dev/$h"$'\n'* ]]; then echo "/dev/$h"; fi
  done < <(find "$usb" -path '*/hidraw/hidraw*' -name 'hidraw*' -printf '%f\n' 2>/dev/null)
}
devs=()
for _ in $(seq 50); do
  mapfile -t devs < <(fido_devs | grep .)
  [ "${#devs[@]}" = 0 ] || break
  [ -n "$usb" ] || break
  sleep 0.2
done
[ "${#devs[@]}" != 0 ] || { echo "no FIDO2 device${usb:+ below $usb}" >&2; exit 0; }

meta_get() { sed -n "s/^$1=//p" "$2"; }

# Find the slot of a plugged-in key: a silent assertion (no PIN, no touch)
# only succeeds on the key that holds the credential.
dev="" meta=""
shopt -s nullglob
for d in "${devs[@]}"; do
  for m in "$slots"/slot-*.meta; do
    printf '%s\n%s\n%s\n' "$(b64rand)" "$(meta_get rp "$m")" "$(meta_get credid "$m")" \
      >"$tmp/probe.in"
    if fido2-assert -G -t up=false -i "$tmp/probe.in" "$d" </dev/null >/dev/null 2>&1; then
      dev=$d meta=$m
      break 2
    fi
  done
done
[ -n "$meta" ] || { echo "no slot in $slots for ${devs[*]}" >&2; exit 0; }
slot=$(basename "$meta" .meta)
echo "using $slot on $dev" >&2

# get_pin [ERROR]: FIDO2 PIN via pinentry (Assuan), or fail if cancelled
get_pin() {
  local out line pin=""
  out=$(
    {
      echo "SETTITLE OpenPGP software keys"
      echo "SETDESC Enter the FIDO2 PIN of your security key ($slot) to unlock the OpenPGP software keys of%0A$cert"
      echo "SETPROMPT FIDO2 PIN:"
      echo "SETTIMEOUT 120"
      [ -z "${1:-}" ] || echo "SETERROR $1"
      echo GETPIN
      echo BYE
    } | "$pinentry" 2>/dev/null
  ) || true
  while IFS= read -r line; do
    case $line in
    "D "*) pin=${line#D } ;;
    esac
  done <<<"$out"
  [ -n "$pin" ] || return 1
  pin=${pin//%0A/$'\n'}
  pin=${pin//%0D/$'\r'}
  pin=${pin//%25/%}
  printf '%s' "$pin"
}

h="" err=""
for _ in 1 2 3; do
  pin=$(get_pin "$err") || { echo "PIN entry cancelled" >&2; exit 0; }
  printf '%s\n%s\n%s\n%s\n' "$(b64rand)" "$(meta_get rp "$meta")" \
    "$(meta_get credid "$meta")" "$(meta_get salt "$meta")" >"$tmp/assert.in"
  # Notification until fido2-assert returns (the notifier withdraws it when its
  # stdin closes).
  exec 3> >(sequoia-keystore-touch-notify "Touch your security key to unlock the OpenPGP software keys")
  # setsid: no controlling terminal, so libfido2's readpassphrase reads the PIN
  # from stdin. Always with PIN (UV): the output differs with and without UV.
  if printf '%s\n' "$pin" | setsid -w fido2-assert -G -h -v -i "$tmp/assert.in" "$dev" \
    >"$tmp/assert.out" 2>"$tmp/assert.err"; then
    exec 3>&-
    h=$(tail -n1 "$tmp/assert.out")
    break
  fi
  exec 3>&-
  if grep -q FIDO_ERR_PIN_INVALID "$tmp/assert.err"; then
    err="Wrong PIN, try again"
    continue
  fi
  cat "$tmp/assert.err" >&2
  notify "Could not unlock the OpenPGP software keys" "$(grep -o 'FIDO_ERR_[A-Z_]*' "$tmp/assert.err" | head -n1)"
  exit 1
done
unset pin
if [ "$(printf '%s' "$h" | base64 -d 2>/dev/null | wc -c)" != 32 ]; then
  echo "no hmac-secret output" >&2
  exit 1
fi

s=$(sq_with "$h" decrypt --output - "${meta%.meta}.pgp" 2>/dev/null) || {
  echo "could not decrypt ${meta%.meta}.pgp" >&2
  exit 1
}
unset h

if unlocked "$s"; then
  echo "unlocked the keys of $cert" >&2
  notify --urgency=low --expire-time=5000 "OpenPGP software keys unlocked" "$cert"
else
  echo "the unwrapped password did not unlock the keys of $cert" >&2
  notify "Could not unlock the OpenPGP software keys" "The unwrapped password was not accepted"
  exit 1
fi
