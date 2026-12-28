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
BUDGET = 300


def run(*cmd: str) -> str:
    return subprocess.run(cmd, capture_output=True, text=True, check=True).stdout


def changed_files(base: str, head: str) -> list[str]:
    """ملفات الـdiff. بيستخدم تلات نقط لو الأساس مش سلف (زي force-push)."""
    try:
        run("git", "merge-base", "--is-ancestor", base, head)
        spec = f"{base}..{head}"
    except subprocess.CalledProcessError:
        spec = f"{base}...{head}"
    return [l.strip() for l in run("git", "diff", "--name-only", spec).splitlines() if l.strip()]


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
        code = [f for f in changed if f.startswith(("lib/", "test/"))]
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
        elif not code:
            selected = []
            if pubspec:
                # سطر الإصدار مش تغيير عام، بس مش «أدوات» كمان — الرسالة
                # الغلط بتخلّي اللي بيقرا الرن يفتكر إن pubspec مش بيأثر.
                reason = ("pubspec.yaml: سطر version: بس — مش تغيير عام، ومفيش تست بيتأثر"
                          if not pubspec_general else "pubspec.yaml: تغيير عام")
            elif tooling_only:
                reason = "تغيير في أدوات/وركفلوز بس — مفيش تست لازم"
            else:
                reason = "مفيش تغيير في lib/ أو test/ — مفيش تست لازم"
        else:
            rev = reach_map(tests)
            pick: set[str] = set()
            for f in code:
                if f.startswith("test/"):
                    pick.add(f)
                pick.update(rev.get(f, []))
            if not pick:
                print("FAIL: الـdiff مس lib/ أو test/ والاختيار طلع صفر — "
                      "بوابة بتعدّي من غير فحص.", file=sys.stderr)
                return 1
            if len(pick) > BUDGET:
                mode, selected = "all", tests
                reason = (f"المختار {len(pick)} تست — أكتر من ميزانية {BUDGET}، "
                          f"السويت الكاملة أرخص من بوابة بتتقطع")
            else:
                selected = sorted(pick)
                reason = "الـdiff مس كود — التستات اللي بتوصل للملفات المتغيّرة"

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
