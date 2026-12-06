# git gpg.program (gpg.format = openpgp) shim that signs and verifies with sq
# instead of gpg/gpg-agent. Implements only what git itself uses:
#
# - sign: `PROGRAM --status-fd=2 -bsau KEY`
#   payload on stdin; stdout: armored detached signature (non-empty, ending in LF).
#   stderr: a line starting "[GNUPG:] SIG_CREATED ". KEY is passed verbatim:
#   user.signingKey, -S<key>, or the committer ident "Name <email>" when
#   user.signingKey is unset.
# - verify: `PROGRAM --keyid-format=long --status-fd=1 --verify SIGFILE -``
#   payload on stdin; exit 0 and "\n[GNUPG:] GOODSIG " on stdout (not the first
#   line); exactly one *SIG line; VALIDSIG field 1 = signing fpr, field 10 = primary fpr;
#   TRUST_* sets %GT, and merge/pull.
#   --verify-signatures need at least MARGINAL. stderr is shown to the user
#   (and copied into merge messages of signed tags).
#
# Trust is fail-open: sq's trust model doesn't map onto GnuPG's.
# - authenticated by sq (or a cert in $GIT_SQ_GPG_SIGNERS)  -> TRUST_FULLY
# - valid, but the certificate can't be authenticated       -> TRUST_MARGINAL
# - bad signature                                           -> BADSIG
# - missing certificate / anything else                     -> ERRSIG
#
# The status details come from scraping sq's human-readable output, so a
# change in sq's wording turns good signatures into ERRSIG (fails closed).

# long key ID: v4 = last 16 hex digits of the fingerprint, v6 = first 16
keyid() {
  if ((${#1} == 40)); then echo "${1:24:16}"; else echo "${1:0:16}"; fi
}

sign() {
  local key=$1 sig using
  local -a signer
  if [[ $key =~ \<([^>]+)\> ]]; then
    signer=(--signer-email "${BASH_REMATCH[1]}")
  elif [[ $key == *@* ]]; then
    signer=(--signer-email "$key")
  else
    key=${key//[[:space:]]/}
    key=${key#0x}
    key=${key%!}
    signer=(--signer "$key")
  fi

  # global: the EXIT trap runs after this function's locals are gone
  err=$(mktemp)
  trap 'rm -f "$err"' EXIT
  # No --batch: that would also suppress the card PIN prompt.
  # $(...) buffers, so all of stdin is consumed before anything is written.
  if ! sig=$(sq sign "${signer[@]}" --signature-file - - 2>"$err") || [[ -z $sig ]]; then
    cat "$err" >&2
    exit 1
  fi
  using=$(grep -oE 'using [0-9A-F]+' "$err" | head -n1 | cut -d' ' -f2) || true

  printf '%s\n' "$sig"
  printf '[GNUPG:] SIG_CREATED D 0 0 00 %s %s\n' "$(date +%s)" "$using" >&2
}

verify() {
  local sigfile=$1 out rc=0 fpr uid trust
  local -a signers=()
  if [[ -n ${GIT_SQ_GPG_SIGNERS-} ]]; then
    signers=(--signer-file "$GIT_SQ_GPG_SIGNERS")
  fi

  out=$(sq --batch verify "${signers[@]}" --signature-file "$sigfile" - 2>&1) || rc=$?
  printf '%s\n' "$out" >&2

  local re_good='Authenticated signature made by ([0-9A-F]+) \(([^)]*)\)'
  local re_unauth="Can't authenticate signature made by ([0-9A-F]+) \(([^)]*)\): the certificate can't be authenticated"
  local re_bad='Error verifying signature made by ([0-9A-F]+)'
  local re_any='made by ([0-9A-F]+)'

  echo "[GNUPG:] NEWSIG"
  if ((rc == 0)) && [[ $out =~ $re_good ]]; then
    fpr=${BASH_REMATCH[1]} uid=${BASH_REMATCH[2]}
    trust=FULLY
  elif [[ $out =~ $re_unauth ]]; then
    fpr=${BASH_REMATCH[1]} uid=${BASH_REMATCH[2]}
    trust=MARGINAL
  elif [[ $out =~ $re_bad ]]; then
    echo "[GNUPG:] BADSIG $(keyid "${BASH_REMATCH[1]}") <unknown>"
    exit 1
  else
    fpr=0000000000000000
    [[ $out =~ $re_any ]] && fpr=${BASH_REMATCH[1]}
    echo "[GNUPG:] ERRSIG $(keyid "$fpr") 0 0 00 0 9"
    exit 1
  fi

  echo "[GNUPG:] GOODSIG $(keyid "$fpr") $uid"
  echo "[GNUPG:] VALIDSIG $fpr 1970-01-01 0 0 4 0 0 0 00 $fpr"
  echo "[GNUPG:] TRUST_$trust 0 sq"
}

mode='' arg=''
while (($#)); do
  case "$1" in
  -bsau | --verify)
    mode=$1 arg=${2?"git-sq-gpg: $1 needs an argument"}
    shift
    ;;
  --status-fd=* | --keyid-format=* | -) ;;
  *)
    echo "git-sq-gpg: unsupported argument: $1" >&2
    exit 2
    ;;
  esac
  shift
done

case "$mode" in
-bsau) sign "$arg" ;;
--verify) verify "$arg" ;;
*)
  echo "git-sq-gpg: only git's -bsau and --verify invocations are supported" >&2
  exit 2
  ;;
esac
