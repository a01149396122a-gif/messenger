#!/usr/bin/env python3
"""يختار التستات اللي تتشغّل في البوابة السريعة، من الـdiff مش من قايمة ثابتة.

ليه: قايمة ثابتة بتختار ملفات "نقية" بس، وده بيخلّي ملفات زي
`lib/features/chats/chat_list_screen.dart` (٦٧ ملف widget، صفر ملف نقي) تعدّي
من غير ما تتفتح ولا مرة. البوابة اللي بتفحص حاجة تانية غير اللي اتغيرت
أوهم أمان.

المنطق:
  ١) المتغيّر = git diff --name-only base..head
  ٢) أي ملف "عام" اتغيّر (pubspec / lib/theme / lib/config / assets / ...)
     → شغّل الكل. ملف أساسي معناه كل حاجة ممكن تكون اتأثرت.
  ٣) غير كده: لكل ملف متغيّر في lib/ أو test/، كل تست (نقي أو widget)
     استيراداته بتوصله (closure كامل) → يتشغّل.
  ٤) الـdiff فاضي أو حصل خطأ → شغّل الكل. الفشل هنا معناه البوابة مبتفحصش.

المخرج: مسار كل تست في سطر، على stdout أو في --out.
"""
from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys

IMPORT = re.compile(r"^\s*(?:import|export)\s+'([^']+)'", re.M)

# أي تغيير هنا معناه إن كل التستات ممكن تكون اتأثرت.
GENERAL_PREFIXES = (
    "pubspec.yaml",
    "pubspec.lock",
    "analysis_options.yaml",
    "lib/theme/",
    "lib/config/",
    "lib/l10n/",
    "lib/main.dart",
    "lib/app.dart",
    "assets/",
    "web/",
    "android/",
    "ios/",
)

# ملفات البوابة نفسها: لو اتغيّرت، التستات هي اللي بتحكم عليها — شغّل الكل.
GENERAL_EXACT = {
    "tool/test_failures_gate.py",
    "tool/fast_tests.py",
    "scripts/release_gate.py",
    "scripts/agent_conflict_check.py",
    "scripts/release_gate_symbols.txt",
}


def run(*cmd: str) -> str:
    return subprocess.run(cmd, capture_output=True, text=True, check=True).stdout


def changed_files(base: str, head: str) -> list[str]:
    """ملفات الـdiff. بيستخدم نقطتين لو الأساس مش سلف (زي force-push)."""
    try:
        run("git", "merge-base", "--is-ancestor", base, head)
        spec = f"{base}..{head}"
    except subprocess.CalledProcessError:
        spec = f"{base}...{head}"
    out = run("git", "diff", "--name-only", spec)
    return [line.strip() for line in out.splitlines() if line.strip()]


def pubspec_version_only(base: str, head: str) -> bool:
    """هل التغيير في pubspec.yaml محصور في سطر `version:`؟

    سطر الإصدار مش بيأثر على أي تست، فاعتباره «ملف عام» كان بيقتل البوابة
    السريعة عند كل إصدار (٦٦١ تست في job سقفه ١٥ دقيقة). أي تغيير تاني في
    نفس الملف بيرجّع False ويمشي على قاعدة «شغّل الكل».
    """
    try:
        diff = run("git", "diff", "-U0", f"{base}..{head}", "--", "pubspec.yaml")
    except subprocess.CalledProcessError:
        return False
    lines = [
        l for l in diff.splitlines()
        if (l.startswith("+") or l.startswith("-")) and not l.startswith(("+++", "---"))
    ]
    if not lines:
        return False
    return all(l[1:].strip().startswith("version:") for l in lines)


def resolve(path: str, importer: str) -> str | None:
    if importer.startswith("test/") and not os.path.exists(path):
        return None
    return path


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
    out: list[str] = []
    for dirpath, _dirs, files in os.walk("test"):
        for f in files:
            if f.endswith("_test.dart"):
                out.append(os.path.join(dirpath, f))
    return sorted(out)


def reaches(test: str, targets: set[str]) -> bool:
    seen: set[str] = set()
    stack = imports_of(test)
    while stack:
        cur = stack.pop()
        if cur in seen:
            continue
        seen.add(cur)
        if cur in targets:
            return True
        if cur.endswith(".dart") and os.path.exists(cur):
            stack.extend(imports_of(cur))
    return False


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

    reason = ""
    selected: list[str] = []
    # targeted = البوابة السريعة، all = السويت الكاملة.
    mode = "targeted"
    try:
        changed = changed_files(args.base, args.head)
    except subprocess.CalledProcessError as e:
        print(f"WARN: git diff فشل ({e}); هستخدم الكل.", file=sys.stderr)
        changed = []
        reason = "مش قادر أحدد الـdiff"

    if not changed:
        selected = tests
        mode = "all"
        reason = reason or "الـdiff فاضي — شغّل الكل"
    else:
        general = [f for f in changed if f.startswith(GENERAL_PREFIXES) or f in GENERAL_EXACT]
        code = [f for f in changed if f.startswith(("lib/", "test/"))]
        if general and general == ["pubspec.yaml"] and pubspec_version_only(args.base, args.head):
            selected = []
            reason = "سطر version: في pubspec بس — مفيش تست بيتأثر"
        elif general:
            selected = tests
            mode = "all"
            reason = f"ملف عام اتغيّر ({', '.join(general[:3])}) — شغّل الكل"
        elif not code:
            selected = []
            reason = "مفيش تغيير في lib/ أو test/ — مفيش تست لازم"
        else:
            targets = set(code)
            selected = [t for t in tests if t in targets or reaches(t, targets)]
            reason = "الـdiff مس كود — التستات اللي بتوصل للملفات المتغيّرة"
            if not selected:
                # مفيش تست بيوصل للي اتغيّر: ده مش سبب نعدّي، ده سبب نشتغل الكل.
                selected = tests
                mode = "all"
                reason = "مفيش تست بيوصل للملفات المتغيّرة — شغّل الكل (تغطية ناقصة)"

    with open(args.out, "w", encoding="utf-8") as fh:
        fh.write("\n".join(selected) + ("\n" if selected else ""))

    with open(args.mode_out, "w", encoding="utf-8") as fh:
        fh.write(mode + "\n")

    print(f"الوضع: {mode}")
    print(f"السبب: {reason}")
    print(f"متغيّر: {len(changed)} ملف | مختار: {len(selected)} تست من {len(tests)}")
    for f in changed[:10]:
        print(f"  ~ {f}")
    if len(changed) > 10:
        print(f"  … و{len(changed) - 10} كمان")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
