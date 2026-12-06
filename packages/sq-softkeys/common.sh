# Shared by sq-softkeys-unlock and sq-softkeys-pinentry.
# Callers set:
# - cert (fingerprint)
# - slots (slot directory)
# - usb (sysfs path of the USB device to limit the search to, or empty)
# - pinentry (the real pinentry program)
# - tmp (a private temporary directory).

b64rand() { head -c32 /dev/urandom | base64 -w0; }
notify() { notify-send --app-name=Sequoia --icon=dialog-password "$@" 2>/dev/null || true; }
meta_get() { sed -n "s/^$1=//p" "$2"; }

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

# take_lock wait|try: serialise unlocking (plug-in unit, pinentry wrapper), so
# there's never more than one FIDO2 prompt. Held on fd 9 until the process,
# and any background job that inherited fd 9, exits. "try" fails instead of
# waiting.
take_lock() {
  exec 9>>"${XDG_RUNTIME_DIR:-/tmp}/sq-softkeys-$UID.lock"
  if [ "$1" = try ]; then flock -n 9; else flock 9; fi
}

# Touched by sq-softkeys-unlock after it unlocked the keys, so the pinentry
# wrapper can tell without running sq (see pinentry.sh).
unlocked_marker() { printf '%s' "${XDG_RUNTIME_DIR:-/tmp}/sq-softkeys-$UID.unlocked"; }

# A throwaway message, and one encrypted to CERT (if it can encrypt), for
# checking and unlocking the keys: sq has no `key unlock`.
prepare_canary() {
  echo sq-softkeys >"$tmp/msg"
  has_enc=false
  if sq --batch encrypt --for "$cert" --without-signature \
    --output "$tmp/canary.pgp" "$tmp/msg" 2>/dev/null; then
    has_enc=true
  fi
}

# unlocked [SECRET]: whether CERT's keys can sign and decrypt, unlocking them
# with SECRET on the way (needs prepare_canary)
unlocked() {
  sq_with "${1:-}" sign --signer "$cert" --message --output - "$tmp/msg" \
    >/dev/null 2>&1 || return 1
  if $has_enc; then
    sq_with "${1:-}" decrypt --output - "$tmp/canary.pgp" >/dev/null 2>&1 || return 1
  fi
}

# FIDO2 devices (below $usb, if set)
fido_devs() {
  local all h
  all=$(fido2-token -L 2>/dev/null | cut -d: -f1)
  if [ -z "$usb" ]; then
    printf '%s\n' "$all"
    return
  fi
  while IFS= read -r h; do
    if [[ $'\n'$all$'\n' == *$'\n'"/dev/$h"$'\n'* ]]; then echo "/dev/$h"; fi
  done < <(find "$usb" -path '*/hidraw/hidraw*' -name 'hidraw*' -printf '%f\n' 2>/dev/null)
}

# find_slot: sets dev and meta to a plugged-in FIDO2 device and the slot it
# holds, or fails. A silent assertion (no PIN, no touch) only succeeds on the
# key that holds the credential. With $usb, waits up to 10s for its hidraw
# node, which may appear a moment after the USB device.
find_slot() {
  local devs=() d m
  dev="" meta=""
  for _ in $(seq 50); do
    mapfile -t devs < <(fido_devs | grep .)
    [ "${#devs[@]}" = 0 ] || break
    [ -n "$usb" ] || break
    sleep 0.2
  done
  shopt -s nullglob
  for d in "${devs[@]}"; do
    for m in "$slots"/slot-*.meta; do
      printf '%s\n%s\n%s\n' "$(b64rand)" "$(meta_get rp "$m")" "$(meta_get credid "$m")" \
        >"$tmp/probe.in"
      if fido2-assert -G -t up=false -i "$tmp/probe.in" "$d" </dev/null >/dev/null 2>&1; then
        dev=$d meta=$m
        return 0
      fi
    done
  done
  return 1
}

# Assuan percent-escaping (for SETDESC etc. and D lines)
assuan_escape() {
  local s=${1//%/%25}
  s=${s//$'\n'/%0A}
  printf '%s' "${s//$'\r'/%0D}"
}

# pinentry_getpin DESC PROMPT [ERROR]: the entered value, or fail if cancelled
pinentry_getpin() {
  local out line value=""
  out=$(
    {
      echo "SETTITLE OpenPGP software keys"
      echo "SETDESC $(assuan_escape "$1")"
      echo "SETPROMPT $2"
      echo "SETTIMEOUT 120"
      [ -z "${3:-}" ] || echo "SETERROR $(assuan_escape "$3")"
      echo GETPIN
      echo BYE
    } | "$pinentry" 2>/dev/null
  ) || true
  while IFS= read -r line; do
    case $line in
    "D "*) value=${line#D } ;;
    esac
  done <<<"$out"
  [ -n "$value" ] || return 1
  value=${value//%0A/$'\n'}
  value=${value//%0D/$'\r'}
  printf '%s' "${value//%25/%}"
}

# pinentry_confirm DESC: whether the user clicked OK
pinentry_confirm() {
  local out
  out=$(
    {
      echo "SETTITLE OpenPGP software keys"
      echo "SETDESC $(assuan_escape "$1")"
      echo "SETTIMEOUT 120"
      echo CONFIRM
      echo BYE
    } | "$pinentry" 2>/dev/null
  ) || true
  # the last line is the answer to BYE; CONFIRM's is the one before
  [[ $(tail -n2 <<<"$out" | head -n1) == OK* ]]
}

# unwrap: print S, using the slot found by find_slot (FIDO2 PIN via
# pinentry, then a touch). Returns 0, 1 (error) or 3 (cancelled).
unwrap() {
  local h="" err="" pin slot
  slot=$(basename "$meta" .meta)
  for _ in 1 2 3; do
    pin=$(pinentry_getpin "Enter the FIDO2 PIN of your security key (${slot#slot-}) to unlock the OpenPGP software keys of
$cert" "FIDO2 PIN:" "$err") || return 3
    printf '%s\n%s\n%s\n%s\n' "$(b64rand)" "$(meta_get rp "$meta")" \
      "$(meta_get credid "$meta")" "$(meta_get salt "$meta")" >"$tmp/assert.in"
    # A notification until fido2-assert returns (the notifier withdraws it
    # when its stdin closes). Its stdout must not be our (captured) stdout.
    exec 3> >(sequoia-keystore-touch-notify "Touch your security key to unlock the OpenPGP software keys" >&2)
    # setsid: no controlling terminal, so libfido2's readpassphrase reads the
    # PIN from stdin. Always with PIN (UV): the output differs without UV.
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
    notify "Could not unlock the OpenPGP software keys" \
      "$(grep -o 'FIDO_ERR_[A-Z_]*' "$tmp/assert.err" | head -n1)"
    return 1
  done
  if [ "$(printf '%s' "$h" | base64 -d 2>/dev/null | wc -c)" != 32 ]; then
    echo "no hmac-secret output" >&2
    return 1
  fi
  # `--home none` because the slot is only password protected & a sq using the
  # default home blocks while another sq (usually the one that started the
  # pinentry wrapper) waits for its password prompt.
  sq --home none --batch --password-file <(printf '%s' "$h") \
    decrypt --output - "${meta%.meta}.pgp" 2>/dev/null || {
    echo "could not decrypt ${meta%.meta}.pgp" >&2
    return 1
  }
}
