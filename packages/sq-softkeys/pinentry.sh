# sq-softkeys-pinentry: a pinentry for sq ($SQ_PINENTRY) that answers
# password prompts for the software subkeys of $SQ_SOFTKEYS_CERT itself, with
# the password S unwrapped from a slot in $SQ_SOFTKEYS_SLOTS (FIDO2 PIN and
# touch on a plugged-in security key; asks to plug one in otherwise).
# Afterwards it also unlocks the cert's other subkeys in the background.
# Everything else (card PINs, other keys, a retry after an error) goes to the
# real pinentry, $PINENTRY.
#
# sq starts a new pinentry for each attempt and sends (Assuan) OPTION,
# SETTITLE, SETDESC, [SETERROR,] SETPROMPT, GETPIN and BYE. A softkey prompt's
# SETDESC contains "<cert fingerprint>/<subkey fingerprint>".

cert=${SQ_SOFTKEYS_CERT:?} slots=${SQ_SOFTKEYS_SLOTS:?} usb=""
pinentry=${PINENTRY:?the real pinentry}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Assuan error codes (source: pinentry)
err_cancelled="ERR 83886179 Operation cancelled <Pinentry>"
err_general="ERR 83886081 General error <Pinentry>"

buffer=() desc="" has_error=false proxying=false secret=""

# The real pinentry, started on demand with the buffered commands replayed.
# real_read ECHO: read its response up to OK/ERR, echoing it if ECHO is 1.
real_read() {
  local r
  # shellcheck disable=SC2154 # REAL is set by coproc
  while IFS= read -r r <&"${REAL[0]}"; do
    [ "$1" != 1 ] || printf '%s\n' "$r"
    case $r in OK* | ERR*) return 0 ;; esac
  done
  [ "$1" != 1 ] || echo "$err_general"
}
real_cmd() {
  # shellcheck disable=SC2154 # REAL is set by coproc
  printf '%s\n' "$1" >&"${REAL[1]}"
  real_read "$2"
}
real_start() {
  coproc REAL { exec "$pinentry"; }
  real_read 0
  local l
  for l in "${buffer[@]}"; do real_cmd "$l" 0; done
  proxying=true
}

# get_secret: S on stdout; returns 0, 1 (error) or 3 (cancelled)
get_secret() {
  local rc
  while ! find_slot; do
    pinentry_confirm "Plug in your security key to unlock the OpenPGP software keys of
$cert

Then click OK." || return 3
  done
  rc=0
  unwrap || rc=$?
  return $rc
}

echo "OK sq-softkeys-pinentry"
while IFS= read -r line; do
  if $proxying; then
    real_cmd "$line" 1
    [ "${line%% *}" != BYE ] || break
    continue
  fi
  case ${line%% *} in
  GETPIN)
    if ! $has_error && [[ ${desc^^} == *"${cert^^}/"* ]]; then
      # No sq (default home) in here: it would block until our parent sq,
      # which waits for us, is done.
      touch "$tmp/start"
      take_lock try || take_lock wait
      if [ "$(unlocked_marker)" -nt "$tmp/start" ]; then
        # The plug-in unit unlocked the keys while we waited for the lock.
        # sq would refuse a password for an unlocked key, so cancel; the next
        # try works.
        notify "OpenPGP software keys were just unlocked" "Please try again."
        echo "$err_cancelled"
        continue
      fi
      rc=0
      secret=$(get_secret) || rc=$?
      case $rc in
      0)
        printf 'D %s\nOK\n' "$(assuan_escape "$secret")"
        continue
        ;;
      3)
        echo "$err_cancelled"
        continue
        ;;
      esac
      # an error: fall back to the real pinentry (which asks for S)
    fi
    real_start
    real_cmd "$line" 1
    ;;
  SETDESC)
    desc=${line#SETDESC }
    buffer+=("$line")
    echo OK
    ;;
  SETERROR)
    has_error=true
    buffer+=("$line")
    echo OK
    ;;
  BYE)
    echo OK
    break
    ;;
  *)
    buffer+=("$line")
    echo OK
    ;;
  esac
done

# Like gpg-agent: one unlock unlocks all subkeys. Do the rest in the
# background once sq (our parent) is done with the one it asked for (it would
# refuse to unlock an already unlocked key). The job inherits the lock (fd 9),
# so the plug-in unit waits for it and then finds everything unlocked.
if [ -n "$secret" ]; then
  parent=$PPID
  (
    trap - EXIT
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    tail --pid="$parent" -f /dev/null
    prepare_canary
    unlocked "$secret" || true
  ) </dev/null >/dev/null 2>&1 &
fi
