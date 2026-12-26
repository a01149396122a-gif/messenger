#!/usr/bin/env bash
# بوابة ممنوعات AI_RULES.md — الإصدار ٢
#
# ليه اتغيّر الشكل: النسخة الأولى كانت بتعفي *ملف كامل* بالاسم في
# scripts/rules_baseline.txt، فأي حد يقدر يزوّد عشرة ألوان خام جوه ملف معفي
# والبوابة تفضل خضرا. دلوقتي كل سطر في الـbaseline هو:
#
#     القاعدة | الملف | العدد المسموح | شكل المخالفة
#
# يعني الإعفاء بقى مربوط بالملف + القاعدة + شكل السطر، وبعدد محدّد. أي مخالفة
# زيادة (أو سطر جديد مختلف) بتحمّر البوابة، والعدد ممنوع يزيد: الأداة نفسها
# بترفض تكتب عدد أكبر من اللي كان.
#
# الاستخدام:
#   bash scripts/check_rules.sh                  # الفحص (اللي بيشتغل في CI)
#   bash scripts/check_rules.sh --write-baseline # بعد ما تصلّح، نزّل العدد
#
# الأسرار مش بتتحط في الـbaseline خالص: لازم تتصفّح وتتشال من الكود.
set -euo pipefail

cd "$(dirname "$0")/.." || exit 2
BASE=scripts/rules_baseline.txt
KNOWN_RULES="raw_color silent_catch secret arabic_typo"
WRITE=0
MIGRATE=0
[ "${1:-}" = "--write-baseline" ] && WRITE=1
[ "${1:-}" = "--migrate-baseline" ] && MIGRATE=1

note() { printf '%s\n' "$*"; }
die() { printf 'خطأ: %s\n' "$*" >&2; exit 2; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# ---------------------------------------------------------------- ١) ألوان خام
# مسموح في: theme (التوكنز)، core/design_tokens، app_design (الباليتات).
# ملاحظة: الحد [^A-Za-z0-9_] قبل Colors. مقصود. النسخة القديمة كانت بتلمّ
# AppChatColors.of(context) و AppColors.x كأنها ألوان خام — دول أصلاً
# الـaccessor بتاع التوكنز، واللمّة دي كانت بتوسّخ الـbaseline بلا سبب.
raw_color_occ() {
  grep -rn --include=*.dart -E 'Color\(0x|(^|[^A-Za-z0-9_])Colors\.' lib \
    | grep -vE '^lib/theme/|^lib/core/design_tokens/|^lib/design/app_design\.dart' \
    | grep -v 'design-lint: ok' \
    | sed -E 's@^([^:]+):([0-9]+):(.*)$@raw_color|\1|\2|\3@' || true
}

# ------------------------------------------------------- ٢) catch فاضي أو صامت
silent_catch_occ() {
  grep -rn --include=*.dart -E 'catch \((_|e|[a-z]+)\) \{\s*\}' lib \
    | grep -v 'design-lint: ok' \
    | sed -E 's@^([^:]+):([0-9]+):(.*)$@silent_catch|\1|\2|\3@' || true
}

# ------------------------------------------------------------------ ٣) أسرار
# الفحص ده مش بيدوّر على كلمة "service_role" (الكلمة دي موجودة بشكل شرعي في
# ٥٩ ملف SQL كـgrant) — بيدوّر على *قيمة* مفتاح: توكن JWT، مفتاح Supabase
# السري، مفتاح خاص، باسورد توقيع الأندرويد، مفاتيح مزوّدين معروفة.
#
# بيغطي الريبو كله (dart + supabase/ + android/ + ملفات الإعدادات)، مش
# lib/*.dart بس. استثناء صريح: ملفات البوابة نفسها (الأنماط مكتوبة جواها).
#
# اللي مش موجود عن قصد: مفاتيح بتتصمّم إنها تكون في العميل — مفتاح
# Firebase (AIza...) ومفتاح Supabase الـpublishable. دي معرّفات مش أسرار،
# والحماية بتيجي من الـrules. لو حد عايزها تتفحص، سطر واحد في الأنماط.
secret_occ() {
  local pat="$work/secret.patterns"
  cat > "$pat" <<'PATTERNS'
sb_secret_[A-Za-z0-9_-]{8,}
eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}
-----BEGIN [A-Z ]*PRIVATE KEY-----[A-Za-z0-9+/=]{20,}
(storePassword|keyPassword)[[:space:]]*[=:][[:space:]]*["'][^"']{3,}["']
AKIA[0-9A-Z]{16}
ghp_[A-Za-z0-9]{30,}
github_pat_[A-Za-z0-9_]{20,}
xox[baprs]-[A-Za-z0-9-]{10,}
sk_live_[A-Za-z0-9]{20,}
SUPABASE_SERVICE_ROLE_KEY[[:space:]]*=[[:space:]]*["']?[A-Za-z0-9_.-]{24,}
PATTERNS

  scan_list > "$work/scan.files"
  tr '\n' '\0' < "$work/scan.files" \
    | xargs -0 grep -nIE -f "$pat" -- 2>/dev/null \
    | grep -v 'design-lint: ok' \
    | sed -E 's@^([^:]+):([0-9]+):(.*)$@secret|\1|\2|\3@' || true
}

# كل ملفات الريبو النصية اللي بنفحصها، من غير مخرجات البناء والـvendor.
scan_list() {
  find . \
    \( -path ./.git -o -path ./build -o -path ./.dart_tool -o -path ./node_modules \
       -o -path ./.idea -o -path ./ios/Pods -o -path ./test/failures \) -prune -o \
    -type f -print \
    | sed 's|^\./||' \
    | grep -vxE 'scripts/check_rules\.sh|scripts/rules_baseline\.txt' \
    | LC_ALL=C sort
}

# أخطاء إملائية عربية مؤكدة في نصوص الواجهة. القايمة بتكبر لما نلاقي
# غلطة: «ملها» بدل «ليها» كانت ظاهرة على الشاشة شهور ومحدش لقطها.
#
# القاعدة دي **مش** مدقّق إملائي: كلمات قليلة، كل واحدة غلط بشكل مؤكد ومش
# جزء من كلمة تانية (grep بالكلمة الكاملة).
arabic_typo_occ() {
  # Python عشان حدود الكلمة العربية: grep -P هنا مبني من غير دعم UTF-8.
  python3 - "$work/typo.out" <<'PYEOF'
import os, re, sys
words = ["ملها"]  # غلط مؤكد؛ الصح «ليها»
out = sys.argv[1]
rx = re.compile(r"(?<![\u0621-\u064A])(?:" + "|".join(map(re.escape, words)) + r")(?![\u0621-\u064A])")
with open(out, "w", encoding="utf-8") as fh:
    for root in ("lib", "test"):
        for dirpath, _dirs, files in os.walk(root):
            for name in files:
                if not name.endswith(".dart"):
                    continue
                path = os.path.join(dirpath, name)
                with open(path, encoding="utf-8", errors="replace") as src:
                    for n, line in enumerate(src, 1):
                        if rx.search(line):
                            fh.write("arabic_typo|%s|%d|%s\n" % (path, n, line.strip()))
PYEOF
  cat "$work/typo.out" 2>/dev/null || true
}

# كل المخالفات: rule|file|line|snippet
collect() {
  { raw_color_occ; silent_catch_occ; secret_occ; arabic_typo_occ; } > "$work/raw"
  awk -F'|' '{
      rule=$1; file=$2; line=$3;
      snippet=$0; sub(/^[^|]*\|[^|]*\|[^|]*\|/, "", snippet);
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", snippet);
      gsub(/[[:space:]]+/, " ", snippet);
      printf "%s|%s|%s|%s\n", rule, file, line, snippet
    }' "$work/raw" | LC_ALL=C sort -u > "$work/actual"
}

# ---------------------------------------------------------------- المقارنة
# allowed: rule|file|snippet -> عدد مسموح
# actual : rule|file|snippet -> عدد موجود
compare() {
  awk -F'|' -v bfile="$BASE" -v rules="$KNOWN_RULES" '
    BEGIN { n=split(rules, rl, " "); for (i=1;i<=n;i++) known[rl[i]]=1 }
    FILENAME == bfile {
      if ($0 ~ /^[[:space:]]*#/ || $0 ~ /^[[:space:]]*$/) next
      if (NF < 4) { printf "BAD|%s\n", $0; next }
      rule=$1; file=$2; cnt=$3
      if (!(rule in known)) { printf "BADRULE|%s\n", $0; next }
      if (cnt !~ /^[0-9]+$/) { printf "BADCOUNT|%s\n", $0; next }
      snippet=$0; sub(/^[^|]*\|[^|]*\|[^|]*\|/, "", snippet)
      key=rule "|" file "|" snippet
      allowed[key]+=cnt
      next
    }
    {
      rule=$1; file=$2; line=$3
      snippet=$0; sub(/^[^|]*\|[^|]*\|[^|]*\|/, "", snippet)
      key=rule "|" file "|" snippet
      actual[key]++
      where[key]=where[key] " " line
      next
    }
    END {
      for (k in actual) {
        a=actual[k]; b=allowed[k]+0
        if (a > b) {
          split(k, p, "|")
          extra=a-b
          split(substr(where[k],2), L, " ")
          start=length(L)-extra+1
          for (i=start;i<=length(L);i++)
            printf "NEW|%s|%s|%s|%s|%d|%d\n", p[1], p[2], L[i], p[3], b, a
        }
      }
      for (k in allowed) {
        a=actual[k]+0; b=allowed[k]
        if (a < b) {
          split(k, p, "|")
          printf "STALE|%s|%s|%d|%d|%s\n", p[1], p[2], b, a, p[3]
        }
      }
    }' "$BASE" "$work/actual" 2>/dev/null || true
}

rule_name() {
  case "$1" in
    raw_color)    printf 'ألوان خام بره التوكنز' ;;
    silent_catch) printf 'catch صامت' ;;
    secret)       printf 'أسرار في الكود' ;;
    *)            printf '%s' "$1" ;;
  esac
}

summary_line() {
  local r="$1" have allowed
  have=$(awk -F'|' -v r="$r" '$1==r' "$work/actual" | wc -l | tr -d ' ')
  allowed=$(awk -F'|' -v r="$r" '!/^#/ && NF>=4 && $1==r {s+=$3} END{print s+0}' "$BASE" 2>/dev/null || echo 0)
  printf '%s: %s موجود، %s مسموح' "$(rule_name "$r")" "$have" "$allowed"
}

collect

# الأسرار ممنوعة في الـbaseline من الأساس — مش بنستنى المقارنة تقولنا.
secret_in_base=$(awk -F'|' '!/^[[:space:]]*#/ && $1=="secret" && $3>0' "$BASE" 2>/dev/null | wc -l | tr -d ' ')

# ------------------------------------ ترحيل الشكل القديم (مرة واحدة بس)
# الشكل القديم كان سطر لكل ملف/سطر مخالفة. الترحيل مسموح بس لو كل مخالفة
# موجودة النهاردة كانت متغطية بالشكل القديم — يعني مفيش مخالفة جديدة بتتعفي
# وهي داخلة.
if [ "$MIGRATE" = 1 ]; then
  if grep -qE '^[^|#]*$' "$BASE" 2>/dev/null && ! grep -q '|' "$BASE"; then :; fi
  awk -F'|' 'NR==FNR { if ($0 !~ /^[[:space:]]*#/ && $0 !~ /^[[:space:]]*$/) old[$0]=1; next }
    { if (($2 in old) || (($2 ":" $3) in old)) next; printf "UNCOVERED|%s|%s|%s|%s\n", $1, $2, $3, $4 }' \
    "$BASE" "$work/actual" > "$work/uncovered"
  if [ -s "$work/uncovered" ]; then
    note "مرفوض: المخالفات دي مش متغطية بالـbaseline القديم — تتصلّح الأول:"
    awk -F'|' '{printf "       %s  %s:%s\n", $4, $2, $3}' "$work/uncovered"
    exit 1
  fi
  awk -F'|' '{ key=$1 "|" $2 "|" $4; cnt[key]++ }
    END { for (k in cnt) { split(k, p, "|"); printf "%s|%s|%d|%s\n", p[1], p[2], cnt[k], p[3] } }' \
    "$work/actual" | LC_ALL=C sort > "$work/new_base.body"
  {
    printf '# baseline ممنوعات AI_RULES — الشكل: القاعدة | الملف | العدد | شكل المخالفة\n'
    printf '# العدد ممنوع يزيد. ينزل بس (bash scripts/check_rules.sh --write-baseline بعد الإصلاح).\n'
    printf '# الأسرار ممنوعة هنا: لازم تتصفّح من الكود، مش تتعفي.\n'
    cat "$work/new_base.body"
  } > "$work/new_base"
  cp "$work/new_base" "$BASE"
  note "اترقّل $BASE للشكل الجديد"
  note "$(summary_line raw_color) · $(summary_line silent_catch) · $(summary_line secret)"
  exit 0
fi

# ------------------------------------------------------- وضع كتابة الـbaseline
if [ "$WRITE" = 1 ]; then
  if [ "$(awk -F'|' '$1=="secret"' "$work/actual" | wc -l | tr -d ' ')" != 0 ]; then
    note "مرفوض: فيه أسرار في الكود. الأسرار مش بتتحط في الـbaseline — بتتشال."
    awk -F'|' '$1=="secret" {print "       " $2 ":" $3 "  " $4}' "$work/actual"
    exit 1
  fi
  awk -F'|' '{
      key=$1 "|" $2 "|" $4; cnt[key]++
    } END {
      for (k in cnt) { split(k, p, "|"); printf "%s|%s|%d|%s\n", p[1], p[2], cnt[k], p[3] }
    }' "$work/actual" | LC_ALL=C sort > "$work/new_base.body"

  # ممنوع نزوّد أي عدد. لو زاد، يبقى فيه مخالفة جديدة — تتصلّح مش تتكتب.
  awk -F'|' -v bfile="$BASE" '
    FILENAME == bfile {
      if ($0 ~ /^[[:space:]]*#/ || $0 ~ /^[[:space:]]*$/) next
      if (NF < 4) next
      old[$1 "|" $2] += $3; next
    }
    { new[$1 "|" $2] += $3 }
    END {
      for (k in new) {
        split(k, p, "|")
        if (new[k] > old[k] + 0)
          printf "RAISE|%s|%s|%d|%d\n", p[1], p[2], old[k]+0, new[k]
      }
    }' "$BASE" "$work/new_base.body" > "$work/raises"

  if [ -s "$work/raises" ]; then
    note "مرفوض: الأعداد دي هتزيد — يعني فيه مخالفات جديدة لسه مااتصلّحتش:"
    awk -F'|' '{printf "       %s في %s: كان %s، بقى %s\n", $1, $2, $4, $5}' "$work/raises"
    exit 1
  fi

  {
    printf '# baseline ممنوعات AI_RULES — الشكل: القاعدة | الملف | العدد | شكل المخالفة\n'
    printf '# العدد ممنوع يزيد. ينزل بس (bash scripts/check_rules.sh --write-baseline بعد الإصلاح).\n'
    printf '# الأسرار ممنوعة هنا: لازم تتصفّح من الكود، مش تتعفي.\n'
    cat "$work/new_base.body"
  } > "$work/new_base"
  cp "$work/new_base" "$BASE"
  note "اتكتب $BASE"
  note "$(summary_line raw_color) · $(summary_line silent_catch) · $(summary_line secret)"
  exit 0
fi

# ------------------------------------------------------------------- الفحص
report=$(compare)
fail=0

if [ "$secret_in_base" != 0 ]; then
  note "FAIL أسرار — الـbaseline فيه $secret_in_base سطر سر. ده ممنوع: السر بيتشال من الكود مش بيتعفي."
  fail=1
fi

for r in $KNOWN_RULES; do
  new=$(printf '%s\n' "$report" | awk -F'|' -v r="$r" '$1=="NEW" && $2==r')
  stale=$(printf '%s\n' "$report" | awk -F'|' -v r="$r" '$1=="STALE" && $2==r')
  if [ -n "$new" ]; then
    note "FAIL $(rule_name "$r") — مخالفات فوق العدد المسموح:"
    printf '%s\n' "$new" | awk -F'|' '{
        printf "       %s:%s  %s\n         (مسموح في الملف ده: %s، الموجود: %s)\n", $3, $4, $5, $6, $7
      }'
    fail=1
  fi
  if [ -n "$stale" ]; then
    note "FAIL $(rule_name "$r") — الـbaseline أوسع من الواقع (لازم ينزل):"
    printf '%s\n' "$stale" | awk -F'|' '{
        printf "       %s  %s: مسموح %s، موجود %s — اكتب العدد %s\n", $3, $6, $4, $5, $5
      }'
    note "       (شغّل: bash scripts/check_rules.sh --write-baseline)"
    fail=1
  fi
  if [ -z "$new" ] && [ -z "$stale" ]; then
    note "OK   $(summary_line "$r")"
  fi
done

bad=$(printf '%s\n' "$report" | awk -F'|' '$1=="BAD" || $1=="BADRULE" || $1=="BADCOUNT"')
if [ -n "$bad" ]; then
  note "FAIL شكل الـbaseline غلط (المفروض: قاعدة|ملف|عدد|شكل المخالفة):"
  printf '%s\n' "$bad" | sed 's/^[A-Z]*|/       /'
  fail=1
fi

# نطاق فحص الأسرار — يتطبع عشان يبان إنه مش .dart بس.
scan_total=$(wc -l < "$work/scan.files" | tr -d ' ')
n_supabase=$(grep -c '^supabase/' "$work/scan.files" || true)
n_android=$(grep -c '^android/' "$work/scan.files" || true)
n_config=$(grep -cE '\.(json|ya?ml|toml|properties|gradle|kts|env|ini|cfg|sql)$|(^|/)\.env|pubspec\.yaml' "$work/scan.files" || true)
note "نطاق فحص الأسرار: $scan_total ملف (supabase: $n_supabase، android: $n_android، إعدادات: $n_config)"

exit "$fail"
