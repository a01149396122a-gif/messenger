#!/usr/bin/env bash
# worktree معزول لكل وكيل — عشان مفيش وكيلين يكتبوا في نفس الـworking tree.
#
# القاعدة اللي السكربت ده بيخدمها: وكيل واحد = worktree واحد = فرع قصير العمر
# (agent/<name>/<task>) متفرّع من فرع التكامل. الدمج بيحصل في مكان واحد
# (الـIntegrator) بعد الفحوصات، مش بـpush مباشر على integration/next.
#
# الاستخدام:
#   ./scripts/agent_worktree.sh create a1 chat-mark-read
#   ./scripts/agent_worktree.sh list
#   ./scripts/agent_worktree.sh sync   a1 chat-mark-read   # rebase على الأساس
#   ./scripts/agent_worktree.sh remove a1 chat-mark-read
#
# فرع الأساس افتراضيًا origin/integration/next. لو شغال على فرع تاني:
#   BASE_BRANCH=origin/ui/polish-294 ./scripts/agent_worktree.sh create a1 task
#
# مكان الـworktrees افتراضيًا: ../kokly-worktrees جنب الريبو (برّه الشجرة،
# فمش بيوسّخها). غيّره بـ WORKTREE_PARENT=/path.
set -euo pipefail

CMD="${1:-}"
AGENT="${2:-}"
TASK="${3:-}"
BASE="${BASE_BRANCH:-origin/integration/next}"
ROOT="$(git rev-parse --show-toplevel)"
WORKTREE_PARENT="${WORKTREE_PARENT:-$(dirname "$ROOT")/kokly-worktrees}"

usage() {
  cat <<'USAGE'
Usage:
  agent_worktree.sh create <agent_name> <task_slug>
  agent_worktree.sh sync   <agent_name> <task_slug>
  agent_worktree.sh remove <agent_name> <task_slug>
  agent_worktree.sh list

Env:
  BASE_BRANCH       فرع الأساس (افتراضي origin/integration/next)
  WORKTREE_PARENT   مكان الـworktrees (افتراضي ../kokly-worktrees)
USAGE
  exit 1
}

check_args() {
  [[ -z "$AGENT" || -z "$TASK" ]] && usage
  if [[ ! "$AGENT" =~ ^[a-zA-Z0-9_-]+$ || ! "$TASK" =~ ^[a-zA-Z0-9_-]+$ ]]; then
    echo "خطأ: الاسم والمهمة حروف/أرقام/شرطة بس (بدون مسافات أو /)." >&2
    exit 2
  fi
}

case "$CMD" in
  create)
    check_args
    BRANCH="agent/${AGENT}/${TASK}"
    DIR="${WORKTREE_PARENT}/${AGENT}-${TASK}"
    mkdir -p "$WORKTREE_PARENT"
    git fetch origin --prune
    if ! git rev-parse --verify --quiet "refs/remotes/${BASE}" >/dev/null; then
      echo "خطأ: فرع الأساس ${BASE} مش موجود. اعمل git fetch أو غيّر BASE_BRANCH." >&2
      exit 2
    fi
    if git show-ref --verify --quiet "refs/heads/${BRANCH}"; then
      echo "خطأ: الفرع ${BRANCH} موجود بالفعل. استخدم sync بدل create، أو اسم مهمة تاني." >&2
      exit 2
    fi
    git worktree add -b "$BRANCH" "$DIR" "$BASE"
    echo "Created worktree: $DIR"
    echo "Branch: $BRANCH  (base: $BASE @ $(git rev-parse --short "$BASE"))"
    echo "Next: cd \"$DIR\" && flutter pub get"
    ;;
  sync)
    check_args
    DIR="${WORKTREE_PARENT}/${AGENT}-${TASK}"
    [[ -d "$DIR" ]] || { echo "خطأ: الـworktree $DIR مش موجود." >&2; exit 2; }
    git -C "$DIR" fetch origin --prune
    git -C "$DIR" rebase "$BASE"
    echo "Rebased $DIR onto $BASE"
    ;;
  remove)
    check_args
    DIR="${WORKTREE_PARENT}/${AGENT}-${TASK}"
    BRANCH="agent/${AGENT}/${TASK}"
    [[ -d "$DIR" ]] || { echo "خطأ: الـworktree $DIR مش موجود." >&2; exit 2; }
    git worktree remove "$DIR"
    git branch -d "$BRANCH" || echo "Branch $BRANCH kept (مش مدموج بالكامل)."
    ;;
  list)
    git worktree list
    ;;
  *)
    usage
    ;;
esac
