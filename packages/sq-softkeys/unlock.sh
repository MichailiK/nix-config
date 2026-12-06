# sq-softkeys-unlock CERT SLOTS_DIR [USB_DEVICE_SYSFS_PATH]
#
# Unlocks CERT's software subkeys (signing and encryption) in the running
# keystore server with the password S stored in SLOTS_DIR (see
# sq-softkeys-enroll): finds the plugged-in security key's slot without user
# interaction, asks for its FIDO2 PIN via $PINENTRY (default: pinentry), waits
# for a touch, unwraps S and unlocks the keys by signing and decrypting a
# throwaway message. The keys stay unlocked until the keystore server exits.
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

# wait for a pinentry wrapper that is unlocking right now; then the keys are
# usually unlocked already
take_lock wait
prepare_canary
if unlocked; then
  echo "keys of $cert are already unlocked" >&2
  exit 0
fi

if ! find_slot; then
  echo "no security key with a slot in $slots${usb:+ below $usb}" >&2
  exit 0
fi
echo "using $(basename "$meta" .meta) on $dev" >&2

rc=0
s=$(unwrap) || rc=$?
case $rc in
0) ;;
3)
  echo "PIN entry cancelled" >&2
  exit 0
  ;;
*) exit 1 ;;
esac

if unlocked "$s"; then
  echo "unlocked the keys of $cert" >&2
  touch "$(unlocked_marker)"
  notify --urgency=low --expire-time=5000 "OpenPGP software keys unlocked" "$cert"
else
  echo "the unwrapped password did not unlock the keys of $cert" >&2
  notify "Could not unlock the OpenPGP software keys" "The unwrapped password was not accepted"
  exit 1
fi
