#!/usr/bin/env bash
# بناء APK arm64 جوه Codespace، ورفعه كـrelease asset في المستودع الخاص.
# الحالة بتتكتب في جسم الـrelease عشان المنسّق يقراها من بره.
set -euo pipefail

REPO=a01149396122a-gif/messenger
TAG="apk2-$(date -u +%Y%m%d-%H%M%S)"
TOKEN="${GITHUB_TOKEN:-}"
if [ -z "$TOKEN" ] && command -v gh >/dev/null 2>&1; then TOKEN="$(gh auth token 2>/dev/null || true)"; fi
API="https://api.github.com/repos/$REPO"
REL_ID=""

log() { echo "[apk] $*"; }
brief() { tr -d '\r' < "$1" 2>/dev/null | tail -c 500 | tr '\n' '|' | sed 's/"/'"'"'/g'; }
api() { curl -sS -H "Authorization: Bearer $TOKEN" -H 'Accept: application/vnd.github+json' "$@"; }
status() {
  if [ -n "$REL_ID" ]; then
    api -X PATCH "$API/releases/$REL_ID" -d "{\"body\":\"$1\"}" >/dev/null 2>&1 || true
  fi
}
fail() { status "FAILED: $1"; log "FAILED: $1"; exit 1; }
trap 'fail "error at line $LINENO"' ERR

[ -n "$TOKEN" ] || { log "no GitHub token in this codespace"; exit 1; }

RESP="$(api -X POST "$API/releases" -d "{\"tag_name\":\"$TAG\",\"name\":\"APK $TAG\",\"body\":\"starting\",\"prerelease\":true}")"
REL_ID="$(printf '%s' "$RESP" | sed -n 's/.*"id": *\([0-9][0-9]*\).*/\1/p' | head -1)"
[ -n "$REL_ID" ] || { log "release create failed: $RESP"; exit 1; }
log "release $TAG id=$REL_ID"
status "1/6 release created"

if ! java -version 2>&1 | grep -q 'version "17'; then
  status "2/6 installing JDK 17"
  sudo apt-get update -qq >/dev/null 2>&1 || true
  sudo apt-get install -y -qq openjdk-17-jdk >/dev/null 2>&1 || true
fi
java -version > /tmp/java.txt 2>&1 || true
head -2 /tmp/java.txt || true

export PATH="/tmp/flutter/bin:$PATH"
if [ ! -x /tmp/flutter/bin/flutter ]; then
  status "3/6 downloading Flutter 3.50.3"
  curl -fL --retry 3 -o /tmp/flutter.tar.xz https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.3-stable.tar.xz || fail "flutter download"
  tar -xJf /tmp/flutter.tar.xz -C /tmp || fail "flutter extract"
fi
git config --global --add safe.directory /tmp/flutter || true
export PATH="/tmp/flutter/bin:$PATH"
flutter --version > /tmp/fv.txt 2>&1 || true
head -3 /tmp/fv.txt || true

export ANDROID_HOME=/tmp/android-sdk
export ANDROID_SDK_ROOT=/tmp/android-sdk
if [ ! -x "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" ]; then
  status "4/6 installing Android cmdline-tools"
  for u in 11076708 13114758 12266719 10406996 9477386; do
    if curl -fL --retry 2 -o /tmp/cmdline.zip "https://dl.google.com/android/repository/commandlinetools-linux-${u}_latest.zip"; then break; fi
  done
  [ -f /tmp/cmdline.zip ] || fail "cmdline-tools download"
  rm -rf /tmp/cmdline-x
  mkdir -p /tmp/cmdline-x "$ANDROID_HOME/cmdline-tools"
  unzip -q -o /tmp/cmdline.zip -d /tmp/cmdline-x || fail "unzip cmdline-tools"
  rm -rf "$ANDROID_HOME/cmdline-tools/latest"
  mv /tmp/cmdline-x/cmdline-tools "$ANDROID_HOME/cmdline-tools/latest" || fail "move cmdline-tools"
fi
yes 2>/dev/null | "$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager" --licenses >/dev/null 2>&1 || true

cd "$(git rev-parse --show-toplevel)" || fail "repo root"
status "5/6 building arm64 APK"
flutter pub get > /tmp/pubget.txt 2>&1 || { status "FAILED: pub get :: $(brief /tmp/pubget.txt)"; tail -20 /tmp/pubget.txt; exit 1; }
if ! flutter build apk --release --split-per-abi --target-platform android-arm64 > /tmp/build.txt 2>&1; then
  status "FAILED: build :: $(brief /tmp/build.txt)"
  tail -30 /tmp/build.txt || true
  exit 1
fi
tail -3 /tmp/build.txt || true

F=build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
[ -f "$F" ] || fail "apk missing"
SZ=$(stat -c%s "$F")
SHA=$(sha256sum "$F" | cut -d' ' -f1)
VER=$(sed -n 's/^version: //p' pubspec.yaml)
log "built $SZ bytes, version $VER, sha $SHA"

status "6/6 uploading APK size=$SZ version=$VER"
api -X POST -H 'Content-Type: application/vnd.android.package-archive' --data-binary @"$F" \
  "https://uploads.github.com/repos/$REPO/releases/$REL_ID/assets?name=app-release-${VER%%+*}.apk" > /tmp/up.json || true
URL=$(sed -n 's/.*"browser_download_url": *"\([^"]*\)".*/\1/p' /tmp/up.json | head -1)
if [ -z "$URL" ]; then
  ERR=$(head -c 300 /tmp/up.json)
  status "FAILED: asset upload: $ERR"
  log "upload failed: $ERR"
  exit 1
fi
status "DONE version=$VER size=$SZ sha256=$SHA url=$URL"
log "DONE $URL"
