#!/usr/bin/env python3
"""بوابة فشل السويت: تفشل لو ظهر فشل جديد أو زاد رقم.

المدخل: لوج `flutter test --reporter compact` (من ملف أو stdin).
المقارنة: `.github/test_failures_baseline.txt` (سطر لكل ملف: `<عدد> <مسار>`).

الفكرة: الفشل الموجود مش بيوقف الشغل، لكن الفشل الجديد بيوقفه — عشان الرقم
ينزل وميطلعش. أي تحسّن (رقم أقل) بيعدّي، وبيتنصح بتحديث البيسلاين.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

BASE = Path(__file__).resolve().parent.parent / ".github" / "test_failures_baseline.txt"
LINE = re.compile(r"(test/[A-Za-z0-9_./-]+\.dart): .*\[E\]")
# سطر النتيجة النهائي في --reporter compact:
#   +2949 ~159 -363: Some tests failed.
#   +3012: All tests passed!
SUMMARY = re.compile(r"(?:\d+:\d+ )?\+\d+(?: ~\d+)?(?: -\d+)?: (?:All tests passed!|Some tests failed\.?)")

# ملفات «runner»: بتشغّل ملفات تست تانية جوه عمليات منفصلة، فكل فشل جوه ملف
# تابع بيتحسب مرتين — مرة في ملفه ومرة في الـrunner. عدّ مزدوج = بوابة بتقول
# «فشلين» على فشل واحد، فبنستثنيهم من العدّ خالص.
RUNNER_FILES = {
    "test/audit/regression_all_test.dart",
}


def load_baseline() -> dict[str, int]:
    out: dict[str, int] = {}
    for raw in BASE.read_text(encoding="utf-8").splitlines():
        raw = raw.strip()
        if not raw or raw.startswith("#"):
            continue
        parts = raw.split(None, 1)
        if len(parts) != 2 or not parts[0].isdigit():
            continue
        out[parts[1].strip()] = int(parts[0])
    return out


def count_failures(text: str) -> dict[str, int]:
    counts: dict[str, int] = {}
    for m in LINE.finditer(text):
        path = m.group(1)
        if path in RUNNER_FILES:
            continue
        counts[path] = counts.get(path, 0) + 1
    return counts


def main() -> int:
    text = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace") if len(sys.argv) > 1 else sys.stdin.read()
    # لوج فاضي أو مقطوع = البوابة مش بتقدر تحكم. من غير الفحص ده، أي لوج ناقص
    # (سقف وقت، timeout، tee اتقطع) بيعدّي كـ"مفيش فشل جديد" — بوابة بتعدّي من
    # غير ما تفحص أسوأ من مفيش بوابة.
    if not SUMMARY.search(text):
        # اللوج المقطوع لازم يقول آخر تست بدأ — من غيره اللي بيقرأ الرن
        # بيعرف إن «الرن اتقطع» بس، مش مين علّق.
        tail = [l for l in text.splitlines() if l.strip()][-6:]
        if tail:
            print("آخر سطور اللوج (آخر تست بدأ):")
            for l in tail:
                print("  " + l)
        print("تلميح: --timeout 60s في flutter test بيخلّي التست المعلّق يفشل باسمه بدل ما ياكل السقف كله.")
        print(f"FAIL: اللوج مفيهوش سطر النتيجة النهائي (+N ~N -N: ...). "
              f"الرن اتقطع أو السويت مكمّلتش — مش ممكن الحكم على الفشل. "
              f"حجم اللوج: {len(text)} حرف.")
        return 1

    baseline = load_baseline()
    now = count_failures(text)

    new = sorted(p for p in now if p not in baseline)
    worse = sorted((p, baseline[p], now[p]) for p in now if p in baseline and now[p] > baseline[p])
    better = sorted((p, baseline[p], now[p]) for p in now if p in baseline and now[p] < baseline[p])

    for path, was, is_now in worse:
        print(f"WORSE {path}: كان {was} بقى {is_now}")
    for path in new:
        print(f"NEW   {path}: {now[path]} فشل — مش في البيسلاين")
    for path, was, is_now in better:
        print(f"BETTER {path}: كان {was} بقى {is_now} (حدّث البيسلاين)")

    print(f"baseline files={len(baseline)} named_failures={sum(baseline.values())}")
    print(f"current  files={len(now)} named_failures={sum(now.values())}")

    if new or worse:
        print("FAIL: فيه فشل جديد أو أسوأ من البيسلاين")
        return 1
    print("OK: مفيش فشل جديد")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
