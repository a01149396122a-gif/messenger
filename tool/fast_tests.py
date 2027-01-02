#!/usr/bin/env python3
"""يحدد البوابة السريعة: الوضع (`targeted`/`all`) وقايمة التستات.

ليه: القايمة الثابتة ("الملفات النقية") كانت بتسيب ملفات زي
`chat_list_screen.dart` (٦٧ ملف widget، صفر نقي) تعدّي من غير فحص. والـdiff
بس مش كفاية: التغيير العام (theme / pubspec الحقيقي) محتاج السويت الكاملة،
والـfast مش قادر يشيلها في سقفه.

الوضع:
  all       → السويت الكاملة (job الـfull، سقف ١٢٠ دقيقة)
  targeted  → التستات اللي استيرادتها بتوصل لملف متغيّر بس (job الـfast)

`all` لو:
  - `lib/theme/**` · `lib/main.dart` · `lib/app.dart` · `lib/l10n/**` اتغيّروا
  - `pubspec.yaml` اتغيّر بأي حاجة غير سطر `version:` (سطر الإصدار مش عام)
  - الاختيار أكبر من ميزانية BUDGET — السويت الكاملة أرخص من بوابة بتتقطع

`targeted` بصفر تست مسموح **بس** لو مفيش تغيير في `lib/` أو `test/`
(تغيير في الأدوات/الوركفلوز). ولو فيه تغيير كود واختيار صفر → **يفشل**.

المخرج: --out فيه قايمة التستات، --mode-out فيه `all` أو `targeted`.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys

IMPORT = re.compile(r"^\s*(?:import|export)\s+'([^']+)'", re.M)
# ملفات part بتنتمي لمكتبة الملف اللي بيعمل import. من غير السطر ده
# أي تعديل في chat_boot.dart / chat_send_pipeline.dart / chat_bubble_core.dart
# بيختار صفر تست — لأن محدش بيعمل import لهم، هما جزء من chat_screen.dart.
PART = re.compile(r"^\s*part\s+'([^']+)'\s*;", re.MULTILINE)
VERSION_LINE = re.compile(r"^[-+]\s*version\s*:")

# ملفات عامة بشكل قاطع: تغييرها بيمس كل حاجة — الثيم والأصول وإعداد البناء
# (أيقونة، صلاحية، manifest) بتأثر على اللقطات والسلوك من غير ما تلمس lib.
GENERAL_ALWAYS = (
    "lib/theme/",
    "lib/config/",
    "lib/l10n/",
    "lib/main.dart",
    "lib/app.dart",
    "assets/",
    "web/",
    "android/",
    "ios/",
    "pubspec.lock",
    "analysis_options.yaml",
)
# مسارات مش كود تطبيق: تغييرها بيدخل `targeted` من غير تستات.
TOOLING = (".github/", "tool/", "scripts/", "docs/", "supabase/")

# ميزانية الـfast: لو الاختيار أكبر من كده، السويت الكاملة أرخص من بوابة
# بتتقطع في نصها. الميزانية بتتكيّف مع حجم التغيير الحقيقي، مش مع «الملف ده
# بيتستورد من كام تست» — ٨٦٪ من ملفات lib بتوصل لأكتر من ٥٠ تست (الوسيط ٢٩٤)،
# فقاعدة رقم ثابت صغير بتخلّي السويت الكاملة هي الحالة الشائعة.
# ٣٠٠ كانت بتحوّل أي تغيير بيلفّ أكتر من كده للسويت الكاملة (ساعة+)،
# والرنّات كانت بتتلغي على بعض قبل ما تخلص. analyze نفسه ١٧ ثانية — الوقت
# كله في التست. بوابة android-release بتقبل أي test.yml ناجح على نفس الـSHA
# مهما كان الوضع، فمفيش تجاوز في التغطية لما الوضع يبقى targeted.
BUDGET = 450


def run(*cmd: str) -> str:
    return subprocess.run(cmd, capture_output=True, text=True, check=True).stdout


def is_golden_asset(path: str) -> bool:
    return path.startswith("test/shots/") or path.lower().endswith(".png")


def changed_files(base: str, head: str) -> list[str]:
    """Diff plus any golden PNG touched in the commit range.

    Keeping historical PNG touches matters when a delete/re-add sequence in a
    single push leaves the endpoint tree byte-identical.
    """
    try:
        run("git", "merge-base", "--is-ancestor", base, head)
        diff_spec = f"{base}..{head}"
        history_spec = diff_spec
    except subprocess.CalledProcessError:
        diff_spec = f"{base}...{head}"
        merge_base = run("git", "merge-base", base, head).strip()
        history_spec = f"{merge_base}..{head}"

    files = {
        line.strip()
        for line in run("git", "diff", "--name-only", diff_spec).splitlines()
        if line.strip()
    }
    commits = run("git", "rev-list", history_spec).splitlines()
    for commit in commits:
        touched = run(
            "git", "diff-tree", "--root", "--no-commit-id", "--name-only", "-r", commit
        )
        files.update(
            path.strip()
            for path in touched.splitlines()
            if path.strip() and is_golden_asset(path.strip())
        )
    return sorted(files)


def pubspec_is_version_only(base: str, head: str) -> bool:
    """سطر الإصدار مش بيأثر على أي تست. أي تغيير تاني في pubspec عام."""
    try:
        diff = run("git", "diff", f"{base}..{head}", "--", "pubspec.yaml")
    except subprocess.CalledProcessError:
        return False
    touched = [
        l for l in diff.splitlines()
        if (l.startswith("+") or l.startswith("-")) and not l.startswith(("+++", "---"))
    ]
    if not touched:
        return True
    return all(VERSION_LINE.match(l) for l in touched)


def imports_of(path: str) -> list[str]:
    try:
        src = open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        return []
    out: list[str] = []
    for m in PART.finditer(src):
        uri = m.group(1)
        if uri.startswith("dart:"):
            continue
        out.append(os.path.normpath(os.path.join(os.path.dirname(path), uri)))
    for m in IMPORT.finditer(src):
        uri = m.group(1)
        if uri.startswith("dart:"):
            continue
        if uri.startswith("package:messenger/"):
            out.append("lib/" + uri[len("package:messenger/"):])
        elif uri.startswith("package:"):
            continue
        else:
            out.append(os.path.normpath(os.path.join(os.path.dirname(path), uri)))
    return out


def all_tests() -> list[str]:
    out = []
    for dirpath, _d, files in os.walk("test"):
        for f in files:
            if f.endswith("_test.dart"):
                out.append(os.path.join(dirpath, f))
    return sorted(out)


GOLDEN_MATCH = re.compile(r"matchesGoldenFile\s*\(\s*['\"]([^'\"]+)['\"]")


def golden_test_files(paths: list[str], tests: list[str]) -> list[str]:
    """Map changed PNG goldens to the tests that render them."""
    sources: dict[str, str] = {}
    golden_tests: list[str] = []
    for test in tests:
        try:
            source = open(test, encoding="utf-8", errors="replace").read()
        except OSError:
            continue
        if GOLDEN_MATCH.search(source):
            golden_tests.append(test)
            sources[test] = source

    matched: set[str] = set()
    for golden in paths:
        golden = os.path.normpath(golden).replace("\\", "/")
        filename = os.path.basename(golden)
        for test in golden_tests:
            source = sources[test]
            for ref_match in GOLDEN_MATCH.finditer(source):
                ref = ref_match.group(1).replace("\\", "/")
                candidates = {
                    os.path.normpath(ref).replace("\\", "/"),
                    os.path.normpath(os.path.join("test", ref)).replace("\\", "/"),
                    os.path.normpath(os.path.join(os.path.dirname(test), ref)).replace("\\", "/"),
                }
                if golden in candidates or filename in ref or filename in source:
                    matched.add(test)

    if matched:
        return sorted(matched)

    # If the test uses a computed path, prefer a similarly named shot test.
    similar: set[str] = set()
    for golden in paths:
        stem = os.path.splitext(os.path.basename(golden))[0].casefold()
        for test in golden_tests:
            test_stem = os.path.basename(test).removesuffix("_test.dart").casefold()
            if stem in test_stem or test_stem in stem:
                similar.add(test)
    if similar:
        return sorted(similar)

    # No literal mapping found: run every screenshot test, or all tests if
    # none declares matchesGoldenFile statically, rather than skipping coverage.
    return golden_tests or tests


def reach_map(tests: list[str]) -> dict[str, list[str]]:
    """لكل ملف lib، التستات اللي بتوصله (closure كامل)."""
    rev: dict[str, list[str]] = {}
    for t in tests:
        seen: set[str] = set()
        stack = imports_of(t)
        while stack:
            cur = stack.pop()
            if cur in seen:
                continue
            seen.add(cur)
            if cur.startswith("lib/"):
                rev.setdefault(cur, []).append(t)
            if cur.endswith(".dart") and os.path.exists(cur):
                stack.extend(imports_of(cur))
    return rev


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", required=True)
    ap.add_argument("--head", default="HEAD")
    ap.add_argument("--out", default="/tmp/fast_tests.txt")
    ap.add_argument("--mode-out", default="/tmp/mode.txt")
    ap.add_argument("--mode", action="store_true", help="(متجاهَل) توافق خلفي")
    args = ap.parse_args()

    tests = all_tests()
    if not tests:
        print("FAIL: مفيش أي ملف test/*_test.dart — الريبو مش زي المتوقع.", file=sys.stderr)
        return 1

    try:
        changed = changed_files(args.base, args.head)
    except subprocess.CalledProcessError as e:
        print(f"WARN: git diff فشل ({e}); هستخدم الكل.", file=sys.stderr)
        changed = []

    mode, reason, selected = "targeted", "", []

    if not changed:
        mode, selected, reason = "all", tests, "الـdiff فاضي — شغّل الكل"
    else:
        code = [
            f for f in changed
            if f.startswith("lib/") and f.endswith(".dart")
            or f.startswith("test/") and f.endswith(".dart")
        ]
        goldens = sorted({f for f in changed if is_golden_asset(f)})
        always = [f for f in changed if f.startswith(GENERAL_ALWAYS)]
        pubspec = "pubspec.yaml" in changed
        pubspec_general = pubspec and not pubspec_is_version_only(args.base, args.head)
        tooling_only = all(f.startswith(TOOLING) for f in changed)

        if always:
            mode, selected = "all", tests
            reason = f"ملف عام اتغيّر ({always[0]}) — شغّل الكل"
        elif pubspec_general:
            mode, selected = "all", tests
            reason = "pubspec.yaml اتغيّر بأكتر من سطر الإصدار — شغّل الكل"
        else:
            # الكناري بيتشغّل في كل وضع دايمًا: لو البوابة بتعدّي وهو مفعّل،
            # يبقى البوابة مكسورة. التست نايم إلا لو MESSENGER_CI_CANARY=1.
            CANARY = "test/ci_canary_test.dart"
            pick: set[str] = set()
            if os.path.exists(CANARY) and CANARY in tests:
                pick.add(CANARY)
            if code:
                rev = reach_map(tests)
                for f in code:
                    if f.startswith("test/"):
                        pick.add(f)
                    pick.update(rev.get(f, []))
                # حذف ملف lib من غير أي تست بيمسّه = مش ممكن يكسر حاجة:
                # الملف مش موجود، فمفيش استيراد بيوصل له. الرجوع عن كوميت
                # (revert) كان بيترفض هنا، والرفض كان بيخلي البوابة حمرا
                # على تغيير مضمون إنه آمن. الحذف الصافي بس هو اللي بيعدّي؛
                # الإضافة أو التعديل لسه بيرفضوا صفر اختيار.
                deleted = set()
                try:
                    out = subprocess.run(
                        ["git", "diff", "--diff-filter=D", "--name-only", args.base, args.head],
                        capture_output=True, text=True, check=True).stdout
                    deleted = {l.strip() for l in out.splitlines() if l.strip()}
                except subprocess.CalledProcessError:
                    deleted = set()
                deleted_only = bool(code) and all(f in deleted for f in code)
                if not pick and not goldens and not deleted_only:
                    print("FAIL: الـdiff مس lib/ أو test/ والاختيار طلع صفر — "
                          "بوابة بتعدّي من غير فحص.", file=sys.stderr)
                    return 1
            if goldens:
                pick.update(golden_test_files(goldens, tests))

            if pick:
                if len(pick) > BUDGET:
                    mode, selected = "all", tests
                    reason = (f"المختار {len(pick)} تست — أكتر من ميزانية {BUDGET}، "
                              f"السويت الكاملة أرخص من بوابة بتتقطع")
                else:
                    selected = sorted(pick)
                    reason = (f"golden PNG اتغيّر — شغّل الاختبارات اللي بتستخدمه"
                              if goldens and not code else
                              "الـdiff مس كود أو golden — شغّل التستات المتأثرة")
            elif pubspec:
                selected = []
                reason = ("pubspec.yaml: سطر version: بس — مش تغيير عام، ومفيش تست بيتأثر"
                          if not pubspec_general else "pubspec.yaml: تغيير عام")
            elif tooling_only:
                selected = []
                reason = "تغيير في أدوات/وركفلوز بس — مفيش تست لازم"
            else:
                selected = []
                reason = "مفيش تغيير في lib/ أو test/ — مفيش تست لازم"

    with open(args.out, "w", encoding="utf-8") as fh:
        fh.write("\n".join(selected) + ("\n" if selected else ""))
    with open(args.mode_out, "w", encoding="utf-8") as fh:
        fh.write(mode + "\n")

    print(f"الوضع: {mode}")
    print(f"السبب: {reason}")
    print(f"متغيّر: {len(changed)} ملف | مختار: {len(selected)} تست من {len(tests)}")
    for f in changed[:12]:
        print(f"  ~ {f}")
    if len(changed) > 12:
        print(f"  … و{len(changed) - 12} كمان")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
