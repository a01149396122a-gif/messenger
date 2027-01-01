#!/usr/bin/env bash
# حجز رقم باتش SQL بشكل ذرّي + توليد الملف والـrollback مع بعض.
#
# ليه السكربت ده: الترقيم اليدوي patch_NNN خطر. وكيلين بياخدوا نفس الرقم في
# نفس الوقت، أو واحد بيكتب create or replace فوق نسخة قديمة، والنتيجة باتشين
# بنفس الرقم على نفس الدالة (زي patch_154 و patch_161) أو دالة اتغطّت بنسخة
# أقدم. الرقم هنا بيتحسب من: الشجرة الحالية + كل فروع الـremote والمحلي +
# سجل الحجز supabase/patch_reservations.txt (اللي بيمسك الباتشات اللي لسه
# في دلتا ماوصلتش فرع، وده بالظبط اللي ضيّع ١٧٢ على باتشين في نفس اليوم).
#
# الاستخدام:
#   ./scripts/new_sql_patch.sh mark_read_fix
#   AGENT_NAME=a3 ./scripts/new_sql_patch.sh polls_badge
#
# القواعد اللي القالب بيفرضها (AI_RULES §2): set search_path = ''، revoke من
# public و anon، grant لـauthenticated، و rollback مكتوب من الأول.
set -euo pipefail

SLUG="${1:-}"
if [[ -z "$SLUG" || ! "$SLUG" =~ ^[a-z0-9_]+$ ]]; then
  echo "Usage: $0 <snake_case_slug>" >&2
  exit 2
fi

RESERVATIONS="supabase/patch_reservations.txt"
git fetch origin --prune >/dev/null 2>&1 || true

collect_nums() {
  grep -oE 'patch_[0-9]{3,}' | sed 's/patch_//' | sort -nu
}

MAX_NUM=0
ALL_NUMS="$({
  find supabase -maxdepth 1 -name 'patch_*.sql' -printf '%f\n' 2>/dev/null || true
  for ref in $(git for-each-ref --format='%(refname)' refs/heads/ refs/remotes/); do
    git ls-tree --name-only "$ref" supabase/ 2>/dev/null || true
  done
  if [[ -f "$RESERVATIONS" ]]; then
    grep -E '^patch_[0-9]{3,}' "$RESERVATIONS" || true
  fi
} | collect_nums || true)"

for n in $ALL_NUMS; do
  val=$((10#$n))
  if (( val > MAX_NUM )); then
    MAX_NUM=$val
  fi
done

NEXT_NUM=$(printf "%03d" $((MAX_NUM + 1)))
PATCH_FILE="supabase/patch_${NEXT_NUM}_${SLUG}.sql"
ROLLBACK_FILE="supabase/patch_${NEXT_NUM}_${SLUG}_ROLLBACK.sql"

if [[ -e "$PATCH_FILE" || -e "$ROLLBACK_FILE" ]]; then
  echo "Collision detected: $PATCH_FILE already exists!" >&2
  exit 1
fi

if [[ -f "$RESERVATIONS" ]] && grep -qE "^patch_${NEXT_NUM}_" "$RESERVATIONS"; then
  echo "Collision detected: patch_${NEXT_NUM} already reserved in $RESERVATIONS" >&2
  exit 1
fi

TODAY="$(date -u +%Y-%m-%d)"
AGENT_NAME="${AGENT_NAME:-$(git config user.name 2>/dev/null || echo unknown)}"
BRANCH_NAME="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"

mkdir -p supabase
cat > "$PATCH_FILE" <<EOF
-- ============================================================
-- patch_${NEXT_NUM}_${SLUG}.sql
-- DATE:       ${TODAY}
-- STATUS:     DRAFT
-- DEPENDS_ON: none
-- TOUCHES:    public.<table_or_function>
-- ROLLBACK:   patch_${NEXT_NUM}_${SLUG}_ROLLBACK.sql
-- ============================================================
-- اكتب التعديل هنا. قواعد إلزامية (AI_RULES §2):
-- 1) أي دالة security definer لازم: set search_path = ''
-- 2) revoke all on function ... from public, anon;
-- 3) grant execute on function ... to authenticated;
-- 4) لو بتعدّل دالة موجودة: قارن بآخر patch لمسها قبل ما تحفظ!
-- 5) الكود اللي بينادي RPC جديد لازم يمسك PGRST202/42883 بـfallback لحد
--    ما الحالة تتحول من DRAFT لـAPPLIED.
-- 6) قبل الدمج: python3 scripts/verify_sql_patches.py --base origin/<base>

begin;

-- TODO: التعديل

commit;
EOF

cat > "$ROLLBACK_FILE" <<EOF
-- ============================================================
-- patch_${NEXT_NUM}_${SLUG}_ROLLBACK.sql
-- يرجّع الحالة اللي كانت قبل patch_${NEXT_NUM}_${SLUG}.sql
-- ============================================================

begin;

-- اكتب أوامر التراجع هنا (drop/restore بالحرف).

commit;
EOF

if [[ ! -f "$RESERVATIONS" ]]; then
  printf '%s\n' "# سجل حجز أرقام الباتشات — إضافة فقط، سطر واحد لكل باتش." > "$RESERVATIONS"
fi
printf 'patch_%s_%s agent=%s branch=%s date=%s\n' \
  "$NEXT_NUM" "$SLUG" "$AGENT_NAME" "$BRANCH_NAME" "$TODAY" >> "$RESERVATIONS"

echo "Reserved:"
echo "  $PATCH_FILE"
echo "  $ROLLBACK_FILE"
echo "  (مسجّل في $RESERVATIONS)"
