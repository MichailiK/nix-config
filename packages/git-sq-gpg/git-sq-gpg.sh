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

# OpenPGP algorithm IDs (RFC 9580, RFC 9980) from sequoia's names
pk_algo_id() {
  case $1 in
  RSASign | RSA*Sign-Only*) echo 3 ;;
  RSA*) echo 1 ;;
  ECDSA*) echo 19 ;;
  EdDSA*) echo 22 ;;
  DSA*) echo 17 ;;
  Ed25519) echo 27 ;;
  Ed448) echo 28 ;;
  ML-DSA-65* | MLDSA65*) echo 30 ;;
  ML-DSA-87* | MLDSA87*) echo 31 ;;
  SLH*128s) echo 32 ;;
  SLH*128f) echo 33 ;;
  SLH*256s) echo 34 ;;
  *) echo 0 ;;
  esac
}

hash_algo_id() {
  case $1 in
  SHA1) echo 2 ;;
  RIPEMD160) echo 3 ;;
  SHA256) echo 8 ;;
  SHA384) echo 9 ;;
  SHA512) echo 10 ;;
  SHA224) echo 11 ;;
  SHA3-256 | SHA3_256) echo 12 ;;
  SHA3-512 | SHA3_512) echo 14 ;;
  *) echo 0 ;;
  esac
}

# Sets sig_* from the first signature packet in $1. Only the hashed area is
# trusted for the issuer fingerprint and the creation time.
sig_details() {
  local line value area=none n=0
  sig_version=4 sig_class=00 sig_pk=0 sig_hash=0 sig_time=0 sig_issuer=
  while IFS= read -r line; do
    value=${line#*: }
    case $line in
    [![:space:]]*) ((n++ == 0)) || break ;; # the next top-level packet
    '    Version: '*) sig_version=$value ;;
    '    Type: Binary') sig_class=00 ;;
    '    Type: Text') sig_class=01 ;;
    '    Pk algo: '*) sig_pk=$(pk_algo_id "$value") ;;
    '    Hash algo: '*) sig_hash=$(hash_algo_id "$value") ;;
    '    Hashed area:') area=hashed ;;
    '    '[![:space:]]*) area=none ;;
    '      Signature creation time: '*)
      if [[ $area == hashed ]]; then
        sig_time=$(date -u -d "${value% (critical)}" +%s) || sig_time=0
      fi
      ;;
    '      Issuer Fingerprint: '*)
      [[ $area == hashed ]] && sig_issuer=$value
      ;;
    esac
  done < <(sq packet dump "$1" 2>/dev/null)
}

# Matches regex $2 against each line of $1; on success BASH_REMATCH holds
# the first matching line's groups.
match_line() {
  local line
  while IFS= read -r line; do
    [[ $line =~ $2 ]] && return 0
  done <<<"$1"
  return 1
}

# Whether $2 is the primary key or a subkey of certificate $1
key_of_cert() {
  local keys
  keys=$(sq inspect --cert "$1" 2>/dev/null) || return 1
  grep -qE "^ *(Fingerprint|Subkey): $2\$" <<<"$keys"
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
  local sigfile=$1 out rc=0 fpr uid trust signer
  local sig_version sig_class sig_pk sig_hash sig_time sig_issuer
  local -a signers=()
  if [[ -n ${GIT_SQ_GPG_SIGNERS-} ]]; then
    signers=(--signer-file "$GIT_SQ_GPG_SIGNERS")
  fi

  out=$(sq --batch verify "${signers[@]}" --signature-file "$sigfile" - 2>&1) || rc=$?
  printf '%s\n' "$out" >&2

  # Matched line by line: the user ID may contain parentheses, so it is
  # captured greedily up to the closing parenthesis at the end of the line.
  local re_good='^[[:space:]]*Authenticated signature made by ([0-9A-F]+) \((.*)\)[[:space:]]*$'
  local re_unauth="^[[:space:]]*Can't authenticate signature made by ([0-9A-F]+) \((.*)\): the certificate can't be authenticated"
  local re_bad='Error verifying signature made by ([0-9A-F]+)'
  local re_any='made by ([0-9A-F]+)'

  echo "[GNUPG:] NEWSIG"
  if ((rc == 0)) && match_line "$out" "$re_good"; then
    fpr=${BASH_REMATCH[1]} uid=${BASH_REMATCH[2]}
    trust=FULLY
  elif match_line "$out" "$re_unauth"; then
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

  # The signing key can be a subkey; sq verify only reports the certificate.
  sig_details "$sigfile"
  signer=$fpr
  if [[ -n $sig_issuer && $sig_issuer != "$fpr" ]] && key_of_cert "$fpr" "$sig_issuer"; then
    signer=$sig_issuer
  fi

  # VALIDSIG <fpr> <date> <timestamp> <expires> <version> <reserved> <pk algo> <hash algo> <class> <primary fpr>
  echo "[GNUPG:] GOODSIG $(keyid "$signer") $uid"
  echo "[GNUPG:] VALIDSIG $signer $(date -u -d "@$sig_time" +%F) $sig_time 0 $sig_version 0 $sig_pk $sig_hash $sig_class $fpr"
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
