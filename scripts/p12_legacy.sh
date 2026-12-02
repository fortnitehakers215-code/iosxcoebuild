#!/usr/bin/env bash
# Re-package a .p12 in the older 3DES/SHA1 format that macOS `security import` reads.
# Usage: p12_legacy.sh IN.p12 OUT.p12 OUT_PASSWORD_FILE   (reads P12_PASSWORD from env)
# Prints a plain-language reason when the .p12 can't be read. Never prints secrets.
set -euo pipefail
IN="$1"; OUT="$2"; PASS_OUT="$3"
export P12_PASSWORD="${P12_PASSWORD:-}"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# Prefer a real OpenSSL 3 (Homebrew); macOS's own is LibreSSL.
OSSL=openssl
for c in "$(brew --prefix openssl@3 2>/dev/null)/bin/openssl" /opt/homebrew/opt/openssl@3/bin/openssl /usr/local/opt/openssl@3/bin/openssl; do
  if [ -x "$c" ]; then OSSL="$c"; break; fi
done
echo "Using $("$OSSL" version)"

read_p12() { "$OSSL" pkcs12 "$@" -in "$IN" -passin env:P12_PASSWORD -nodes -out "$TMP/all.pem" 2>>"$TMP/err.txt"; }
if ! read_p12 && ! read_p12 -legacy; then
  err="$(tr '[:upper:]' '[:lower:]' < "$TMP/err.txt")"
  case "$err" in
    *"mac verify"*|*"invalid password"*|*"bad decrypt"*)
      echo "❌ The .p12 password is wrong or missing. Add the right one as P12_PASSWORD in the Signing group." ;;
    *asn1*|*"not enough data"*|*"expecting"*|*"wrong tag"*)
      echo "❌ The P12 variable isn't a valid .p12 file. Copy it again from the kit page (Choose .p12 → Copy value)." ;;
    *)
      echo "❌ Couldn't read the .p12:"; sed 's/^/   /' "$TMP/err.txt" | head -5 ;;
  esac
  exit 1
fi

if ! grep -q "PRIVATE KEY" "$TMP/all.pem"; then
  echo "❌ This .p12 has no private key, so it can't sign. Export it again including the key."
  exit 1
fi

# Keep only the signing certificate that matches the key, plus the key.
"$OSSL" pkey -in "$TMP/all.pem" -out "$TMP/key.pem" 2>/dev/null
"$OSSL" pkcs12 -in "$IN" -passin env:P12_PASSWORD -nokeys -clcerts -out "$TMP/cert.pem" 2>/dev/null \
  || "$OSSL" pkcs12 -legacy -in "$IN" -passin env:P12_PASSWORD -nokeys -clcerts -out "$TMP/cert.pem" 2>/dev/null
echo "Certificate: $("$OSSL" x509 -in "$TMP/cert.pem" -noout -subject 2>/dev/null | sed 's/^subject=//')"
echo "Valid until: $("$OSSL" x509 -in "$TMP/cert.pem" -noout -enddate 2>/dev/null | sed 's/^notAfter=//')"

NEWPASS="$("$OSSL" rand -hex 16)"
printf '%s' "$NEWPASS" > "$PASS_OUT"
NEWPASS="$NEWPASS" "$OSSL" pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" -out "$OUT" \
  -passout env:NEWPASS -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1
echo "Converted to a macOS-compatible .p12."
