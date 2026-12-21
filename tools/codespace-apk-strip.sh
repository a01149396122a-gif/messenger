#!/usr/bin/env bash
# بيشيل مكتبات armeabi-v7a من الـAPK الجاهز (المعمارية arm64 بس)، يعيد التوقيع، يرفعه.
set -euo pipefail
REPO=a01149396122a-gif/messenger
TAG="apk3-$(date -u +%Y%m%d-%H%M%S)"
TOKEN="${GITHUB_TOKEN:-}"
if [ -z "$TOKEN" ] && command -v gh >/dev/null 2>&1; then TOKEN="$(gh auth token 2>/dev/null || true)"; fi
API="https://api.github.com/repos/$REPO"
REL_ID=""
log() { echo "[apk] $*"; }
brief() { tr -d '\r' < "$1" 2>/dev/null | tail -c 500 | tr '\n' '|' | sed 's/"/'"'"'/g'; }
api() { curl -sS -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.github+json' "$@"; }
status() { [ -n "$REL_ID" ] && api -X PATCH "$API/releases/$REL_ID" -d "{\"body\":\"$1\"}" >/dev/null 2>&1 || true; }
fail() { status "FAILED: $1"; log "FAILED: $1"; exit 1; }
trap 'fail "error line $LINENO"' ERR

cd "$(git rev-parse --show-toplevel)"
RESP="$(api -X POST "$API/releases" -d "{\"tag_name\":\"$TAG\",\"name\":\"APK $TAG\",\"body\":\"starting\",\"prerelease\":true}")"
REL_ID="$(printf '%s' "$RESP" | sed -n 's/.*"id": *\([0-9][0-9]*\).*/\1/p' | head -1)"
[ -n "$REL_ID" ] || fail "release create: $RESP"

SDK="${ANDROID_HOME:-/tmp/android-sdk}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1)"
ZIPALIGN="$BT/zipalign"; APKSIGNER="$BT/apksigner"
[ -x "$ZIPALIGN" ] || fail "zipalign not found in $BT"
[ -x "$APKSIGNER" ] || fail "apksigner not found in $BT"
status "1/4 tools ok"

IN=build/app/outputs/flutter-apk/app-release.apk
[ -f "$IN" ] || fail "no built apk"
rm -rf /tmp/fix && mkdir -p /tmp/fix
status "2/4 stripping non-arm64 libs"
python3 - "$IN" /tmp/fix/unsigned.apk <<'PY'
import sys, zipfile
src, dst = sys.argv[1], sys.argv[2]
zin = zipfile.ZipFile(src)
zout = zipfile.ZipFile(dst, 'w')
kept = dropped = 0
for i in zin.infolist():
    n = i.filename
    if n.startswith('lib/') and not n.startswith('lib/arm64-v8a/'):
        dropped += 1
        continue
    if n.startswith('META-INF/') and n.rsplit('.', 1)[-1] in ('RSA', 'SF', 'MF', 'EC', 'DSA'):
        dropped += 1
        continue
    zout.writestr(zipfile.ZipInfo(n, i.date_time), zin.read(n), compress_type=i.compress_type)
    kept += 1
zout.close()
print("kept", kept, "dropped", dropped)
PY
status "3/4 aligning + signing"
"$ZIPALIGN" -f -p 4 /tmp/fix/unsigned.apk /tmp/fix/aligned.apk || fail "zipalign"
KS="$HOME/.android/debug.keystore"
if [ ! -f "$KS" ]; then
  keytool -genkeypair -keystore "$KS" -storepass android -keypass android -alias androiddebugkey \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi
"$APKSIGNER" sign --ks "$KS" --ks-pass pass:android --key-pass pass:android \
  --ks-key-alias androiddebugkey --out /tmp/fix/signed.apk /tmp/fix/aligned.apk || fail "apksigner"
"$APKSIGNER" verify --print-certs /tmp/fix/signed.apk > /tmp/verify.txt 2>&1 || fail "verify: $(brief /tmp/verify.txt)"
"$ZIPALIGN" -c -p 4 /tmp/fix/signed.apk > /dev/null 2>&1 || fail "align check"
SZ=$(stat -c%s /tmp/fix/signed.apk)
SHA=$(sha256sum /tmp/fix/signed.apk | cut -d' ' -f1)
VER=$(sed -n 's/^version: //p' pubspec.yaml)
status "4/4 uploading size=$SZ version=$VER"
api -X POST -H 'Content-Type: application/vnd.android.package-archive' --data-binary @/tmp/fix/signed.apk \
  "https://uploads.github.com/repos/$REPO/releases/$REL_ID/assets?name=app-release-arm64-${VER%%+*}.apk" > /tmp/up.json || true
URL=$(sed -n 's/.*"browser_download_url": *"\([^"]*\)".*/\1/p' /tmp/up.json | head -1)
[ -n "$URL" ] || fail "upload: $(brief /tmp/up.json)"
status "DONE version=$VER size=$SZ sha256=$SHA url=$URL"
log "DONE $SZ $SHA $URL"
