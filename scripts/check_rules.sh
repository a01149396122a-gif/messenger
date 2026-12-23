#!/usr/bin/env bash
# فحص آلي لممنوعات AI_RULES.md اللي بتنفع تتفلتر بـgrep.
#
# الفكرة: القاعدة المكتوبة في ماركداون بتتنسي. الفحص ده بيفشل لو ظهرت مخالفة
# جديدة، وبيسمح بالمخالفات القديمة المكتوبة في scripts/rules_baseline.txt
# عشان ما يبقاش أحمر من أول يوم. أي سطر في الـbaseline بيتشال لما يتصلّح.
set -u

cd "$(dirname "$0")/.." || exit 2
BASE=scripts/rules_baseline.txt
fail=0
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

note() { printf '%s\n' "$*"; }

# ---------------------------------------------------------------- ١) ألوان خام
# مسموح في: theme (التوكنز)، core/design_tokens، app_design (الباليتات).
raw_colors() {
  grep -rn --include=*.dart -E 'Color\(0x|Colors\.' lib \
    | grep -vE '^lib/theme/|^lib/core/design_tokens/|^lib/design/app_design\.dart' \
    | grep -v 'design-lint: ok' \
    | cut -d: -f1 | sort -u
}

# ------------------------------------------------------- ٢) catch فاضي أو صامت
silent_catch() {
  grep -rn --include=*.dart -E 'catch \((_|e|[a-z]+)\) \{\s*\}' lib | cut -d: -f1-2 | sort -u
}

# ------------------------------------------------------------------ ٣) أسرار
secrets() {
  grep -rn --include=*.dart -E 'service_role|BEGIN PRIVATE KEY|keystore\.jks|storePassword' lib | cut -d: -f1-2 | sort -u
}

check() {
  local name="$1" fn="$2"
  "$fn" > "$tmp"
  if [ ! -s "$tmp" ]; then note "OK   $name"; return; fi
  local new
  if [ -f "$BASE" ]; then
    new=$(grep -vxF -f "$BASE" "$tmp" || true)
  else
    new="$tmp"; new=$(cat "$tmp")
  fi
  if [ -n "${new:-}" ]; then
    note "FAIL $name — مخالفات جديدة:"
    printf '%s\n' "$new" | sed 's/^/       /'
    fail=1
  else
    note "OK   $name (كل الموجود في الـbaseline)"
  fi
}

check "ألوان خام بره التوكنز" raw_colors
check "catch صامت" silent_catch
check "أسرار في الكود" secrets

exit "$fail"
