#!/usr/bin/env python3
"""بوابة الفشل بقايمة أسماء — مش بعدد.

الفرق عن `test_failures_gate.py`: ده بيقارن **عدد** الفشل في كل ملف. العدد
بيخفي الحقيقة: ملف فيه ٥ فشل معروف ممكن يبقى فيه ٤ معروفة وواحدة جديدة
والرقم زي ما هو. البوابة دي بتقارن **الأسماء**.

القاعدة:
  - الفشل الموجود في القايمة → يعدّي، ويتطبع في الملخص.
  - أي فشل برّا القايمة → **تفشل** (والـjob بيفشل، مفيش continue-on-error).
  - الفشل اللي في القايمة وبقى يعدّي → بيتشال أوتوماتيك (set-diff بالاسم)
    وبيتكتب في ملف نضيف، عشان القايمة تنزل ومتطلعش.

صيغة القايمة (`.github/test_failures_allowlist.txt`)، سطر لكل حالة:
  test/path_test.dart :: اسم التست بالظبط
  test/path_test.dart :: *            ← أي فشل في الملف ده معروف (استخدمها
                                        بس لما الاسم مش مسجّل، ومعاها سبب)

الاستخدام:
  python3 tool/failure_allowlist_gate.py --log /tmp/suite.log \
      --allowlist .github/test_failures_allowlist.txt [--prune-out FILE] [--write]
"""
from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path

# سطر الفشل في --reporter compact:
#   00:12 +45 -3: test/foo_test.dart: اسم التست [E]
FAIL_LINE = re.compile(r"(test/[A-Za-z0-9_./-]+\.dart): (.*?)\s*\[E\]\s*$")
# سطر النتيجة النهائي:
SUMMARY = re.compile(r"(?:\d+:\d+ )?\+\d+(?: ~\d+)?(?: -\d+)?: (?:All tests passed!|Some tests failed\.?)")
SEP = " :: "


def parse_log(text: str) -> tuple[set[tuple[str, str]], bool]:
    fails: set[tuple[str, str]] = set()
    for line in text.splitlines():
        m = FAIL_LINE.search(line)
        if m:
            fails.add((m.group(1), m.group(2).strip()))
    return fails, bool(SUMMARY.search(text))


def load_allowlist(path: Path) -> tuple[set[tuple[str, str]], set[str]]:
    exact: set[tuple[str, str]] = set()
    wildcard: set[str] = set()
    if not path.exists():
        return exact, wildcard
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if SEP not in line:
            continue
        f, _, name = line.partition(SEP)
        f, name = f.strip(), name.strip()
        if not f:
            continue
        if name == "*":
            wildcard.add(f)
        else:
            exact.add((f, name))
    return exact, wildcard


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log", required=True)
    ap.add_argument("--allowlist", default=".github/test_failures_allowlist.txt")
    ap.add_argument("--prune-out", default="")
    ap.add_argument("--write", action="store_true", help="اكتب القايمة المنقّاة في مكانها")
    args = ap.parse_args()

    log = Path(args.log)
    if not log.exists():
        print(f"FAIL: مفيش لوج على {log}. البوابة بتفشل مقفولة — مش بتعدّي.")
        return 1
    text = log.read_text(encoding="utf-8", errors="replace")

    fails, complete = parse_log(text)
    if not complete:
        print("FAIL: اللوج مفيهوش سطر النتيجة النهائي (+N ~N -N: ...). الرن اتقطع.")
        tail = [l for l in text.splitlines() if l.strip()][-6:]
        if tail:
            print("آخر سطور اللوج (آخر تست بدأ):")
            for l in tail:
                print("  " + l)
        return 1

    allow = Path(args.allowlist)
    exact, wildcard = load_allowlist(allow)

    known_hit = {(f, n) for (f, n) in fails if (f, n) in exact or f in wildcard}
    new = sorted(fails - known_hit)
    stale = sorted(e for e in exact if e not in fails)

    print(f"فشل في الرن: {len(fails)} | معروف في القايمة: {len(known_hit)} | "
          f"جديد: {len(new)} | بقى يعدّي: {len(stale)}")

    if known_hit:
        print("\nفشل معروف (بيعدّي، مسجّل):")
        for f, n in sorted(known_hit):
            print(f"  ~ {f}{SEP}{n}")

    if new:
        print("\n🔴 فشل جديد — مش في القايمة:")
        for f, n in new:
            print(f"  + {f}{SEP}{n}")

    if stale:
        print("\nتحسّن: الحالات دي بقت تعدّي — بتتشال من القايمة:")
        for f, n in stale:
            print(f"  - {f}{SEP}{n}")

    # القايمة المنقّاة: المعروف اللي لسه بيفشل + الوايلدكارد اللي لسه بيفشل.
    if args.prune_out or args.write:
        kept = sorted(known_hit) + sorted(
            (f, "*") for f in wildcard if any(ff == f for ff, _ in fails)
        )
        body = ["# قايمة الفشل المعروف — سطر لكل حالة: <ملف> :: <اسم التست>",
                "# اتولّدت آليًا من رن فعلي. الفشل اللي برّاها بيفشّل البوابة.",
                ""]
        body += [f"{f}{SEP}{n}" for f, n in kept]
        out = Path(args.prune_out) if args.prune_out else allow
        if args.write or args.prune_out:
            out.write_text("\n".join(body) + "\n", encoding="utf-8")
            print(f"\nالقايمة المنقّاة اتكتبت في {out} ({len(kept)} حالة).")

    if new:
        print("\nFAIL: فيه فشل جديد برّا القايمة — البوابة بتفشل.")
        return 1
    print("\nOK: كل فشل في الرن مسجّل في القايمة.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
