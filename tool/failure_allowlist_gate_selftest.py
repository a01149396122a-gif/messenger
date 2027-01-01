#!/usr/bin/env python3
"""سيلف-تست لبوابة القايمة: يثبت الحالتين اللي البوابة موجودة عشانهم.

  ١) فشل معروف بس        → أخضر (exit 0)
  ٢) فشل جديد برّا القايمة → أحمر (exit 1)
  ٣) لوج مقطوع            → أحمر (exit 1)  — بوابة بتعدّي على لوج ناقص أسوأ من مفيش بوابة
  ٤) حالة بقت تعدّي        → أخضر + بتتشال من القايمة

بيشتغل على ملفات مؤقتة، ومش بيلمس القايمة الحقيقية.
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).with_name("failure_allowlist_gate.py")
SUMMARY = "00:10 +40 ~2 -2: Some tests failed.\n"


def run(log: str, allow: str, extra: list[str] | None = None):
    with tempfile.TemporaryDirectory() as td:
        lp = Path(td) / "suite.log"
        ap = Path(td) / "allow.txt"
        lp.write_text(log, encoding="utf-8")
        ap.write_text(allow, encoding="utf-8")
        cmd = [sys.executable, str(GATE), "--log", str(lp), "--allowlist", str(ap)]
        cmd += extra or []
        r = subprocess.run(cmd, capture_output=True, text=True)
        return r.returncode, r.stdout + r.stderr, Path(td)


CASES: list[tuple[str, str, str, int]] = [
    (
        "فشل معروف بس",
        "00:05 +10 -1: test/a_test.dart: بيفتح الشاشة [E]\n" + SUMMARY,
        "test/a_test.dart :: بيفتح الشاشة\n",
        0,
    ),
    (
        "فشل جديد برّا القايمة",
        "00:05 +10 -1: test/a_test.dart: بيفتح الشاشة [E]\n"
        "00:06 +10 -2: test/b_test.dart: حاجة جديدة خالص [E]\n" + SUMMARY,
        "test/a_test.dart :: بيفتح الشاشة\n",
        1,
    ),
    (
        "لوج مقطوع",
        "00:05 +10 -1: test/a_test.dart: بيفتح الشاشة [E]\n",
        "test/a_test.dart :: بيفتح الشاشة\n",
        1,
    ),
    (
        "حالة بقت تعدّي",
        "00:05 +10 -1: test/a_test.dart: بيفتح الشاشة [E]\n" + SUMMARY,
        "test/a_test.dart :: بيفتح الشاشة\ntest/old_test.dart :: اتصلحت خلاص\n",
        0,
    ),
    (
        "وايلدكارد ممنوع افتراضيًا",
        "00:05 +10 -1: test/group_test.dart: أي حالة [E]\n" + SUMMARY,
        "test/group_test.dart :: *\n",
        1,
    ),
    (
        "وايلدكارد مسموح لما يتطلب صريح",
        "00:05 +10 -1: test/group_test.dart: أي حالة [E]\n" + SUMMARY,
        "test/group_test.dart :: *\n",
        0,
        ["--allow-wildcard"],
    ),
    (
        "سطر النتيجة بيقول فشل واللوج مفيهوش [E]",
        "00:05 +10 -3: Some tests failed.\n",
        "",
        1,
    ),
]


def main() -> int:
    bad = 0
    for case in CASES:
        title, log, allow, want = case[0], case[1], case[2], case[3]
        extra = case[4] if len(case) > 4 else None
        code, out, _ = run(log, allow, extra)
        ok = code == want
        print(f"{'✅' if ok else '❌'} {title}: exit={code} (متوقع {want})")
        if not ok:
            bad += 1
            print("   --- مخرجات البوابة ---")
            for line in out.splitlines():
                print("   " + line)
    # الحالة اللي بقت تعدّي لازم تطلع من القايمة المنقّاة
    with tempfile.TemporaryDirectory() as td:
        lp, ap = Path(td) / "l.log", Path(td) / "a.txt"
        lp.write_text("00:05 +10 -1: test/a_test.dart: بيفتح الشاشة [E]\n" + SUMMARY, encoding="utf-8")
        ap.write_text("test/a_test.dart :: بيفتح الشاشة\ntest/old_test.dart :: اتصلحت خلاص\n", encoding="utf-8")
        pruned = Path(td) / "pruned.txt"
        subprocess.run(
            [sys.executable, str(GATE), "--log", str(lp), "--allowlist", str(ap),
             "--prune-out", str(pruned)],
            capture_output=True, text=True,
        )
        body = pruned.read_text(encoding="utf-8") if pruned.exists() else ""
        gone = "اتصلحت خلاص" not in body and "بيفتح الشاشة" in body
        print(f"{'✅' if gone else '❌'} القايمة المنقّاة شالت الحالة اللي بقت تعدّي")
        if not gone:
            bad += 1

    if bad:
        print(f"\nFAIL: {bad} حالة مش زي المتوقع — البوابة مش موثوقة.")
        return 1
    print(f"\nOK: {len(CASES)} حالة + التنقية كلهم صح.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
