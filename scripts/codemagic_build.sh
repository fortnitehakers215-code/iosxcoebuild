#!/usr/bin/env bash
# Build, sign and publish an install page — used by codemagic.yaml.
#
# Env (Codemagic environment variable groups):
#   signing:    CERTIFICATE_P12_BASE64, P12_PASSWORD, PROVISIONING_PROFILE_BASE64
#   cloudflare: CLOUDFLARE_API_TOKEN, CLOUDFLARE_ACCOUNT_ID
#   vars:       DEFAULT_BUNDLE_ID, PAGES_PROJECT
# Without the signing variables it only checks that the app compiles.
set -euo pipefail

cd "${CM_BUILD_DIR:-$(pwd)}"
# Accept the short variable names used in Codemagic as well as the long ones.
CERTIFICATE_P12_BASE64="${CERTIFICATE_P12_BASE64:-${P12:-}}"
PROVISIONING_PROFILE_BASE64="${PROVISIONING_PROFILE_BASE64:-${Provision:-${PROVISION:-}}}"
P12_PASSWORD="${P12_PASSWORD:-${P12_Password:-${Password:-}}}"
export CLOUDFLARE_API_TOKEN="${CLOUDFLARE_API_TOKEN:-${Apitoken:-${APITOKEN:-${ApiToken:-}}}}"
export CLOUDFLARE_ACCOUNT_ID="${CLOUDFLARE_ACCOUNT_ID:-${Accountid:-${ACCOUNTID:-${AccountId:-${AccountID:-}}}}}"
WORK="${TMPDIR:-/tmp}/cloud-xcode"
rm -rf "$WORK" && mkdir -p "$WORK"
BUILD_NO="${BUILD_NUMBER:-1}"
DEFAULT_BUNDLE_ID="${DEFAULT_BUNDLE_ID:-com.example.app}"
PAGES_PROJECT="${PAGES_PROJECT:-cloud-xcode}"
APP=build/Build/Products/Release-iphoneos/App.app
KEYCHAIN="$WORK/signing.keychain-db"

SIGNED=false
if [ -n "${CERTIFICATE_P12_BASE64:-}" ] && [ -n "${PROVISIONING_PROFILE_BASE64:-}" ]; then
  SIGNED=true
else
  echo "⚠️  Signing variables not set — this build only checks that the app compiles."
fi

cleanup() { security delete-keychain "$KEYCHAIN" 2>/dev/null || true; rm -f "$WORK/cert.p12"; }
trap cleanup EXIT

if $SIGNED; then
  echo "== Installing certificate and profile"
  KC_PASS="$(openssl rand -base64 24)"
  printf '%s' "$CERTIFICATE_P12_BASE64" | tr -d ' \r\n' | base64 --decode > "$WORK/cert.p12"
  printf '%s' "$PROVISIONING_PROFILE_BASE64" | tr -d ' \r\n' | base64 --decode > "$WORK/profile.mobileprovision"
  security create-keychain -p "$KC_PASS" "$KEYCHAIN"
  security set-keychain-settings -lut 21600 "$KEYCHAIN"
  security unlock-keychain -p "$KC_PASS" "$KEYCHAIN"
  for ca in AppleWWDRCAG3 AppleWWDRCAG6; do
    curl -fsSL -o "$WORK/$ca.cer" "https://www.apple.com/certificateauthority/$ca.cer" \
      && security import "$WORK/$ca.cer" -k "$KEYCHAIN" -A >/dev/null || true
  done
  echo "Decoded .p12: $(wc -c < "$WORK/cert.p12" | tr -d ' ') bytes · profile: $(wc -c < "$WORK/profile.mobileprovision" | tr -d ' ') bytes"
  if ! security import "$WORK/cert.p12" -P "${P12_PASSWORD:-}" -A -t cert -f pkcs12 -k "$KEYCHAIN" >/dev/null 2>&1; then
    echo "macOS couldn't read this .p12 directly (newer format or password) — converting it…"
    bash scripts/p12_legacy.sh "$WORK/cert.p12" "$WORK/cert-legacy.p12" "$WORK/legacy.pass"
    security import "$WORK/cert-legacy.p12" -P "$(cat "$WORK/legacy.pass")" -A -t cert -f pkcs12 -k "$KEYCHAIN"
    rm -f "$WORK/cert-legacy.p12" "$WORK/legacy.pass"
  fi
  echo "Certificate imported."
  security set-key-partition-list -S apple-tool:,apple: -k "$KC_PASS" "$KEYCHAIN" >/dev/null
  # shellcheck disable=SC2046  # keychain paths have no spaces; splitting is intended
  security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')
  IDENTITY="$(security find-identity -v -p codesigning "$KEYCHAIN" | awk 'NR==1 && $2 ~ /^[0-9A-F]{40}$/ {print $2}')"
  if [ -z "$IDENTITY" ]; then
    security find-identity -p codesigning "$KEYCHAIN"
    echo "❌ No valid signing identity in the .p12 (it must include the private key)."
    exit 1
  fi
  security cms -D -i "$WORK/profile.mobileprovision" > "$WORK/profile.plist"
  python3 scripts/profile_info.py "$WORK/profile.plist" "$DEFAULT_BUNDLE_ID" "$WORK/entitlements.plist" > "$WORK/profile.env"
  cat "$WORK/profile.env"
  while IFS='=' read -r key value; do export "$key=$value"; done < "$WORK/profile.env"
fi

echo "== Generating Xcode project"
command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate
xcodebuild -version

echo "== Compiling"
set +e
xcodebuild build \
  -project App.xcodeproj -scheme App -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath build \
  PRODUCT_BUNDLE_IDENTIFIER="${BUNDLE_ID:-$DEFAULT_BUNDLE_ID}" \
  CURRENT_PROJECT_VERSION="$BUILD_NO" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO > "$WORK/xcodebuild.log" 2>&1
status=$?
set -e
grep -E "error:|BUILD (SUCCEEDED|FAILED)" "$WORK/xcodebuild.log" || true
if [ $status -ne 0 ] || [ ! -d "$APP" ]; then tail -60 "$WORK/xcodebuild.log"; exit 1; fi
$SIGNED || { echo "✅ Compiled. Add the signing variables to get an installable build."; exit 0; }

echo "== Signing"
cp "$WORK/profile.mobileprovision" "$APP/embedded.mobileprovision"
codesign --force --sign "$IDENTITY" --timestamp=none --generate-entitlement-der \
  --entitlements "$WORK/entitlements.plist" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
mkdir -p "$WORK/ipa/Payload" && cp -R "$APP" "$WORK/ipa/Payload/"
rm -f App.ipa && (cd "$WORK/ipa" && zip -qry "$OLDPWD/App.ipa" Payload)
ls -lh App.ipa

if [ -z "${CLOUDFLARE_API_TOKEN:-}" ] || [ -z "${CLOUDFLARE_ACCOUNT_ID:-}" ]; then
  echo "⚠️  Cloudflare variables not set: App.ipa is in the build artifacts, but no install page was published."
  exit 0
fi

echo "== Publishing install page"
CF="https://api.cloudflare.com/client/v4/accounts/$CLOUDFLARE_ACCOUNT_ID/pages/projects"
AUTH=(-H "Authorization: Bearer $CLOUDFLARE_API_TOKEN")
if ! curl -fsS "${AUTH[@]}" "$CF/$PAGES_PROJECT" -o "$WORK/project.json"; then
  curl -fsS "${AUTH[@]}" -H "Content-Type: application/json" -X POST "$CF" \
    -d "{\"name\":\"$PAGES_PROJECT\",\"production_branch\":\"main\"}" -o "$WORK/project.json"
fi
SUBDOMAIN="$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["result"]["subdomain"])' "$WORK/project.json")"
BASE_URL="https://$SUBDOMAIN"

python3 scripts/make_site.py "$APP" App.ipa App/Assets.xcassets/AppIcon.appiconset/icon-1024.png \
  "$BASE_URL" "$EXPORT_METHOD" "$WORK/site"
npx --yes wrangler@3 pages deploy "$WORK/site" --project-name "$PAGES_PROJECT" --branch main --commit-dirty=true

echo ""
echo "📲 Ready: open $BASE_URL/ in Safari on your iPhone and tap Install."
echo "   $BUNDLE_ID · $EXPORT_METHOD profile \"$PROFILE_NAME\" · $DEVICE_COUNT device(s) · expires $PROFILE_EXPIRES"
