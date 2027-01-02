#!/usr/bin/env python3
"""كاشف تعارضات الوكلاء قبل الدمج:

- تداخل ملفات وتداخل سطور بين فرعك وكل فروع الوكلاء التانية على نفس الأساس.
- حراس الملفات الساخنة (chat_screen.dart, supabase_chat_repository.dart, pubspec.yaml ...).
- تكرار import في أي ملف Dart اتعدّل (ده أثر merge غلط شفناه فعليًا في الريبو).
- حماية تعديل `test/shots/`: تحديث الوركفلو أو سطر سبب محدد في رسالة الكوميت.

تصحيحان على النسخة الأصلية (الاتنين كانوا بيطلّعوا نتايج غلط):
1) الملف الجديد بالكامل: الـdiff بيطلع @@ -0,0 +1,N @@ فالنطاق القديم بيطلع
   صفر، وكانت كل الفروع اللي بتلمس نفس الملف بتتعارض وهمي. دلوقتي بناخد
   نطاق السطور المضافة من الناحية اليمين (+)، وبنرجع للناحية الشمال في حالة
   الحذف الصافي.
2) كان بيقارن الـHEAD بفرعه هو نفسه (الاسم "HEAD" مش اسم فرع)، فكل سطر في
   الفرع بيتعارض مع نفسه. دلوقتي بنستثني فرع الـHEAD بالاسم وبالـSHA.

الاستخدام:
  python3 scripts/agent_conflict_check.py --base origin/integration/next --head HEAD
"""
from __future__ import annotations

import argparse
import html
import os
import fnmatch
import re
import subprocess
import sys
from collections import defaultdict
from dataclasses import dataclass

HOTSPOTS = {
    "lib/features/chat/chat_screen.dart",
    "lib/features/chats/chat_list_screen.dart",
    "lib/data/supabase_chat_repository.dart",
    "lib/data/chat_repository.dart",
    "lib/theme/design_tokens.dart",
    "pubspec.yaml",
    "pubspec.lock",
}

HUNK_RE = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
IMPORT_RE = re.compile(r"""^\s*import\s+(['"][^'"]+['"])\s*(?:as\s+\w+)?(?:\s+(?:show|hide)\s+[^;]+)?;""")

# مسافة التسامح: تعديلين قريبين من بعض (٣ سطور) بيتعتبروا متعارضين، لأن الدمج
# بيدوّسهم في بعض وبيطلّع كود مش مفهوم حتى لو git دمجهم من غير تعارض.
MARGIN = 3


@dataclass(frozen=True)
class LineRange:
    start: int
    end: int

    def overlaps(self, other: "LineRange", margin: int = MARGIN) -> bool:
        return not (self.end + margin < other.start or other.end + margin < self.start)


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args],
        capture_output=True,
        text=True,
        check=False,
    )
    if result.returncode != 0:
        return ""
    return result.stdout


def rev(ref: str) -> str:
    return git("rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}").strip()


def is_ancestor(a: str, b: str) -> bool:
    """هل a داخل في b؟ (فرع داخل بالفعل في HEAD مش تعارض)."""
    return subprocess.run(
        ["git", "merge-base", "--is-ancestor", a, b],
        capture_output=True,
    ).returncode == 0


def changed_files(base: str, ref: str) -> list[str]:
    # `--diff-filter=d` بيستثني المحذوف: حذف لقطة = تنظيف، مش إعادة رسم.
    # إعادة الرسم (M/A) محتاجة تفويض الـworkflow أو سطر سبب محدد في الكوميت.
    out = git("diff", "--name-only", "--diff-filter=d", f"{base}...{ref}")
    return [line.strip() for line in out.splitlines() if line.strip()]


def added_files(base: str, ref: str) -> set[str]:
    """الملفات اللي **اتضافت** في المدى (A) — مش المعدّلة.

    لقطة جديدة باينة في المراجعة (الملف كله جديد)، والخطر الحقيقي إن لقطة
    **موجودة** تتغيّر من غير سبب. عشان كده `A` بتعدّي و`M`/`R`/`C` لسه
    محتاجين `goldens-reason:`. التضييق ده معاه تست في
    `test/agent_conflict_check_test.py` بيثبت إن المعدّلة لسه بتفشل.
    """
    out = git("diff", "--name-only", "--diff-filter=A", f"{base}...{ref}")
    return {line.strip() for line in out.splitlines() if line.strip()}


def specific_golden_reason(message: str) -> bool:
    """Only a named, useful reason can authorize a human golden commit."""
    matches = re.findall(r"(?im)^goldens-reason:\s*(.*?)\s*$", message)
    if not matches:
        return False
    generic = {
        "update", "updated", "golden", "goldens", "golden update",
        "goldens update", "update goldens", "update golden images",
        "تحديث", "تحديث اللقطات", "تعديل اللقطات",
    }
    for value in matches:
        reason = " ".join(value.split())
        if len(reason) >= 12 and reason.casefold() not in generic:
            return True
    return False


GOLDENS_REASON_FILE = "goldens_reason.txt"


def golden_file_reasons(ref: str) -> list[tuple[str, str]]:
    """سطور `goldens_reason.txt` على [ref]: (نمط المسار، السبب).

    الشكل زي `test_quality_exceptions.txt`: `path | السبب`. السبب لازم يعدّي
    نفس شرط الرسالة (مش كلمة عامة زي «تحديث»)، عشان الملف ما يبقاش باب
    خلفي يمرّر أي تغيير لقطة.
    """
    try:
        raw = git("show", f"{ref}:{GOLDENS_REASON_FILE}")
    except Exception:
        return []
    out: list[tuple[str, str]] = []
    for line in raw.splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "|" not in line:
            continue
        pattern, reason = line.split("|", 1)
        out.append((pattern.strip(), reason.strip()))
    return out


def golden_file_authorizes(ref: str, path: str) -> bool:
    for pattern, reason in golden_file_reasons(ref):
        if not fnmatch.fnmatch(path, pattern):
            continue
        # نفس شرط رسالة الكوميت بالحرف — سبب مسمّى ومفيد، مش كلمة عامة.
        if specific_golden_reason(f"goldens-reason: {reason}"):
            print(f"golden authorized by {GOLDENS_REASON_FILE}: {path}")
            return True
    return False


def is_goldens_workflow_bot() -> bool:
    """Recognize only the trusted bot running the dedicated update workflow."""
    if os.environ.get("GITHUB_ACTOR") != "github-actions[bot]":
        return False
    workflow_ref = os.environ.get("GITHUB_WORKFLOW_REF", "").casefold()
    return ".github/workflows/update-goldens.yml@" in workflow_ref


def golden_change_is_authorized(base: str, ref: str, path: str) -> bool:
    if is_goldens_workflow_bot():
        return True
    # بديل رسالة الكوميت: ملف أسباب في الريبو. الحارس كان بيقرا السبب من
    # رسالة الكوميت بس، فأي دمج لقطات جاي من فرع تاني (زي goldens/regen)
    # كان بيفضل أحمر مهما كان السبب — والحل الوحيد كان إعادة كتابة التاريخ.
    if golden_file_authorizes(ref, path):
        return True
    commits = git("rev-list", f"{base}..{ref}", "--", path).splitlines()
    if not commits:
        return False
    # Every commit touching this golden needs its own reason. An unrelated
    # reason elsewhere in a multi-commit branch must not authorize it.
    for commit in commits:
        message = git("show", "-s", "--format=%B", commit)
        if not specific_golden_reason(message):
            return False
    return True


def changed_ranges(base: str, ref: str, path: str) -> list[LineRange]:
    diff = git("diff", "-U0", f"{base}...{ref}", "--", path)
    ranges: list[LineRange] = []
    for line in diff.splitlines():
        m = HUNK_RE.match(line)
        if not m:
            continue
        old_start = int(m.group(1))
        old_count = int(m.group(2)) if m.group(2) is not None else 1
        new_start = int(m.group(3))
        new_count = int(m.group(4)) if m.group(4) is not None else 1
        if new_count > 0:
            ranges.append(LineRange(start=new_start, end=new_start + new_count - 1))
        elif old_count > 0:
            ranges.append(LineRange(start=old_start, end=old_start + old_count - 1))
        else:
            ranges.append(LineRange(start=new_start, end=new_start))
    return ranges


def duplicate_imports_in_ref(ref: str, path: str) -> list[str]:
    content = git("show", f"{ref}:{path}")
    if not content:
        return []
    seen: dict[str, int] = defaultdict(int)
    for line in content.splitlines():
        if line.startswith("//"):
            continue
        m = IMPORT_RE.match(line)
        if m:
            seen[line.strip()] += 1
    return [imp for imp, count in seen.items() if count > 1]


def list_active_branches(prefix: str) -> list[str]:
    out = git(
        "for-each-ref",
        "--format=%(refname:short)",
        f"refs/heads/{prefix}",
        f"refs/remotes/origin/{prefix}",
    )
    return sorted({b.strip() for b in out.splitlines() if b.strip()})


def self_refs(head: str) -> set[str]:
    """أسماء/أرقام بتشاور على الفرع الحالي — عشان ما نقارنش الفرع بنفسه."""
    refs: set[str] = set()
    head_sha = rev(head)
    if head_sha:
        refs.add(head_sha)
    name = git("rev-parse", "--abbrev-ref", head).strip()
    if name and name != "HEAD":
        refs.add(name)
        refs.add(f"origin/{name}")
        refs.add(f"remotes/origin/{name}")
    return refs


def markdown_inline(value: str) -> str:
    value = value.replace("\r", " ").replace("\n", " ")
    return html.escape(value, quote=False).replace("|", "\\|").replace("`", "\\`")


def report_gate(errors: list[str], warnings: list[str], success_message: str) -> int:
    for warning in warnings:
        print(f"WARN: {warning}")
    for error in errors:
        print(f"FAIL: {error}")
        escaped = error.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
        print(f"::error title=Agent conflict check::{escaped}")
    result = "FAIL: agent conflict check found errors" if errors else success_message
    print(result)
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        lines = ["## Agent conflict check", "", f"**Result:** {result}"]
        if warnings:
            lines.extend(["", "### Warnings"] + [f"- {markdown_inline(warning)}" for warning in warnings])
        if errors:
            lines.extend(["", "### Errors"] + [f"- {markdown_inline(error)}" for error in errors])
        with open(summary_path, "a", encoding="utf-8") as summary:
            summary.write("\n".join(lines) + "\n")
    return 1 if errors else 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--base", default="origin/integration/next")
    parser.add_argument("--prefix", default="agent/", help="بادئة فروع الوكلاء (افتراضي agent/)")
    parser.add_argument("--head", default="HEAD")
    # على push مفيش فرع أساس مشترك بين الوكلاء، فمقارنة الفروع بتدي ضوضاء
    # (كل الفرق بين الفرعين). بنقارن التغيير نفسه بس.
    parser.add_argument("--no-cross-branch", action="store_true",
                        help="اتخطّى مقارنة فروع الوكلاء (لـpush مش PR)")
    args = parser.parse_args()

    if not rev(args.base):
        return report_gate([f"Base branch {args.base} not found; fetch it first."], [], "OK: inputs valid.")
    if not rev(args.head):
        return report_gate([f"{args.head} not found."], [], "OK: inputs valid.")

    errors: list[str] = []
    warnings: list[str] = []

    head_files = changed_files(args.base, args.head)
    added = added_files(args.base, args.head)
    head_ranges = {f: changed_ranges(args.base, args.head, f) for f in head_files}

    # 1) الملفات الساخنة، اللقطات المرجعية، وتكرار الـimport
    hotspots_touched: list[str] = []
    for path in head_files:
        if path.startswith("test/shots/") and path.endswith(".png"):
            if path in added:
                # الإعفاء بيبان في اللوج، مش بيتخبى.
                print(f"golden ADDED (new file, visible in review): {path}")
            elif not golden_change_is_authorized(args.base, args.head, path):
                errors.append(
                    f"FORBIDDEN golden update without update-goldens workflow or a specific "
                    f"goldens-reason commit line: {path} (KNOWN_BUGS #10)"
                )
        if path in HOTSPOTS:
            hotspots_touched.append(path)
        if path.endswith(".dart"):
            for dup in duplicate_imports_in_ref(args.head, path):
                errors.append(f"DUPLICATE IMPORT in {path}: {dup}")

    # تحذير واحد للرن كله، مش سطر لكل ملف: التحذير المتكرر بيتعلّم الناس
    # يتجاهلوا التحذير نفسه.
    if hotspots_touched:
        warnings.append(
            f"HOTSPOT: {len(hotspots_touched)} ملف ساخن اتلمس "
            f"({', '.join(hotspots_touched)}) — رتّب ترتيب الدمج."
        )

    # 2) مقارنة HEAD ضد كل فروع الوكلاء التانية
    if args.no_cross_branch:
        return report_gate(errors, warnings, "OK: single-branch check passed (cross-branch comparison skipped).")

    mine = self_refs(args.head)
    my_sha = rev(args.head)
    others: list[str] = []
    for branch in list_active_branches(args.prefix):
        if branch in mine:
            continue
        branch_sha = rev(branch)
        if not branch_sha or branch_sha == my_sha:
            continue
        # فرع داخل بالفعل في HEAD (أسلاف) مش تعارض — شغله متضمن عندك.
        if my_sha and is_ancestor(branch_sha, my_sha):
            continue
        others.append(branch)

    for branch in others:
        their_files = set(changed_files(args.base, branch))
        for path in sorted(set(head_files) & their_files):
            my_r = head_ranges.get(path, [])
            their_r = changed_ranges(args.base, branch, path)
            hit_line = False
            for a in my_r:
                for b in their_r:
                    if a.overlaps(b):
                        errors.append(
                            f"LINE CONFLICT with {branch} in {path}: "
                            f"HEAD({a.start}-{a.end}) vs {branch}({b.start}-{b.end})"
                        )
                        hit_line = True
            if not hit_line:
                warnings.append(f"FILE OVERLAP (different lines) with {branch}: {path}")

    return report_gate(errors, warnings, "OK: no multi-agent conflicts detected.")


if __name__ == "__main__":
    raise SystemExit(main())
