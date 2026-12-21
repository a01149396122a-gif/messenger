#!/usr/bin/env bash
# بناء APK موقّع بمفتاح الإصدار الثابت (release.jks من الـCodespaces secret).
set -euo pipefail
REPO=a01149396122a-gif/messenger
TAG="apks-$(date -u +%Y%m%d-%H%M%S)"
TOKEN="${GITHUB_TOKEN:-}"
if [ -z "$TOKEN" ] && command -v gh >/dev/null 2>&1; then TOKEN="$(gh auth token 2>/dev/null || true)"; fi
API="https://api.github.com/repos/$REPO"
REL_ID=""
log() { echo "[apk] $*"; }
brief() { tr -d '\r' < "$1" 2>/dev/null | tail -c 400 | tr '\n' '|' | sed 's/"/'"'"'/g'; }
api() { curl -sS -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.github+json' "$@"; }
status() { [ -n "$REL_ID" ] && api -X PATCH "$API/releases/$REL_ID" -d "{\"body\":\"$1\"}" >/dev/null 2>&1 || true; }
fail() { status "FAILED: $1"; log "FAILED: $1"; exit 1; }
trap 'fail "error line $LINENO"' ERR

cd "$(git rev-parse --show-toplevel)"

[ -n "${ANDROID_KEYSTORE_BASE64:-}" ] || fail "ANDROID_KEYSTORE_BASE64 missing"
[ -n "${KEYSTORE_PASSWORD:-}" ] || fail "KEYSTORE_PASSWORD missing"
[ -n "${KEY_ALIAS:-}" ] || fail "KEY_ALIAS missing"
[ -n "${KEY_PASSWORD:-}" ] || fail "KEY_PASSWORD missing"

RESP="$(api -X POST "$API/releases" -d "{\"tag_name\":\"$TAG\",\"name\":\"APK $TAG\",\"body\":\"starting\",\"prerelease\":true}")"
REL_ID="$(printf '%s' "$RESP" | sed -n 's/.*"id": *\([0-9][0-9]*\).*/\1/p' | head -1)"
[ -n "$REL_ID" ] || fail "release create: $RESP"
status "1/5 release ok, writing keystore"

printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 -d > android/app/release.jks
{
  echo "storePassword=$KEYSTORE_PASSWORD"
  echo "keyPassword=$KEY_PASSWORD"
  echo "keyAlias=$KEY_ALIAS"
  echo "storeFile=release.jks"
} > android/key.properties
log "keystore bytes: $(stat -c%s android/app/release.jks)"

export PATH="/tmp/flutter/bin:$PATH"
export ANDROID_HOME=/tmp/android-sdk
export ANDROID_SDK_ROOT=/tmp/android-sdk
if [ ! -x /tmp/flutter/bin/flutter ]; then
  status "2/5 installing Flutter"
  curl -fL --retry 3 -o /tmp/flutter.tar.xz https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.3-stable.tar.xz || fail "flutter download"
  tar -xJf /tmp/flutter.tar.xz -C /tmp || fail "flutter extract"
  git config --global --add safe.directory /tmp/flutter || true
fi
if [ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
  status "3/5 installing Android cmdline-tools"
  for u in 11076708 13114758 12266719 10406996 9477386; do
    if curl -fL --retry 2 -o /tmp/cmdline.zip "https://dl.google.com/android/repository/commandlinetools-linux-${u}_latest.zip"; then break; fi
  done
  rm -rf /tmp/cmdline-x; mkdir -p /tmp/cmdline-x "$ANDROID_HOME/cmdline-tools"
  unzip -q -o /tmp/cmdline.zip -d /tmp/cmdline-x || fail "unzip"
  mv /tmp/cmdline-x/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest" || fail "move"
fi
yes 2>/dev/null | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses >/dev/null 2>&1 || true

status "4/5 building"
flutter pub get > /tmp/pubget.txt 2>&1 || { status "FAILED pubget: $(brief /tmp/pubget.txt)"; exit 1; }
if ! flutter build apk --release --target-platform android-arm64 > /tmp/build.txt 2>&1; then
  status "FAILED build: $(brief /tmp/build.txt)"; exit 1
fi
tail -2 /tmp/build.txt || true

BT="$(ls -d "$ANDROID_HOME"/build-tools/* 2>/dev/null | sort -V | tail -1)"
rm -rf /tmp/fix && mkdir -p /tmp/fix
python3 - build/app/outputs/flutter-apk/app-release.apk /tmp/fix/unsigned.apk <<'PY'
import sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(src); zout = zipfile.ZipFile(dst, 'w')
for i in zin.infolist():
    n = i.filename
    if n.startswith('lib/') and not n.startswith('lib/arm64-v8a/'):
        continue
    if n.startswith('META-INF/') and n.rsplit('.', 1)[-1] in ('RSA', 'SF', 'MF', 'EC', 'DSA'):
        continue
    zout.writestr(zipfile.ZipInfo(n, i.date_time), zin.read(n), compress_type=i.compress_type)
zout.close()
PY
"$BT/zipalign" -f -p 4 /tmp/fix/unsigned.apk /tmp/fix/aligned.apk || fail "zipalign"
"$BT/apksigner" sign --ks android/app/release.jks --ks-pass "pass:$KEYSTORE_PASSWORD" \
  --key-pass "pass:$KEY_PASSWORD" --ks-key-alias "$KEY_ALIAS" \
  --out /tmp/fix/signed.apk /tmp/fix/aligned.apk || fail "apksigner sign"
"$BT/apksigner" verify --print-certs /tmp/fix/signed.apk > /tmp/certs.txt 2>&1 || fail "verify"
"$BT/zipalign" -c -p 4 /tmp/fix/signed.apk >/dev/null 2>&1 || fail "align check"
SHA1="$(grep -i 'SHA-1 digest' /tmp/certs.txt | head -1 | sed 's/.*: //')"
SHA256C="$(grep -i 'SHA-256 digest' /tmp/certs.txt | head -1 | sed 's/.*: //')"
log "cert sha1: $SHA1"
log "cert sha256: $SHA256C"

SZ=$(stat -c%s /tmp/fix/signed.apk)
SHA=$(sha256sum /tmp/fix/signed.apk | cut -d' ' -f1)
VER=$(sed -n 's/^version: //p' pubspec.yaml)
status "5/5 uploading size=$SZ version=$VER certSHA1=$SHA1 apkSHA=$SHA"
api -X POST -H 'Content-Type: application/vnd.android.package-archive' --data-binary @/tmp/fix/signed.apk \
  "https://uploads.github.com/repos/$REPO/releases/$REL_ID/assets?name=app-release-signed-${VER%%+*}.apk" > /tmp/up.json || true
URL=$(sed -n 's/.*"browser_download_url": *"\([^"]*\)".*/\1/p' /tmp/up.json | head -1)
[ -n "$URL" ] || fail "upload: $(brief /tmp/up.json)"
status "DONE version=$VER size=$SZ certSHA1=$SHA1 apkSHA=$SHA url=$URL"
log "DONE $URL"
