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
import subprocess
import re
import sys
from pathlib import Path

# سطر الفشل في --reporter compact:
#   00:12 +45 -3: test/foo_test.dart: اسم التست [E]
FAIL_LINE = re.compile(r"(test/[A-Za-z0-9_./-]+\.dart): (.*?)\s*\[E\]\s*$")
# سطر النتيجة النهائي:
SUMMARY = re.compile(r"(?:\d+:\d+ )?\+\d+(?: ~\d+)?(?: -\d+)?: (?:All tests passed!|Some tests failed\.?)")
# عدد الفشل من سطر النتيجة نفسه: +3316 ~159 -315: Some tests failed.
SUMMARY_COUNT = re.compile(
    r"(?:\d+:\d+ )?\+\d+(?: ~\d+)? -(?P<failed>\d+): (?:All tests passed!|Some tests failed\.?)"
)
SEP = " :: "


def parse_log(text: str) -> tuple[set[tuple[str, str]], bool, int]:
    """(حالات الفشل بالاسم، فيه سطر نتيجة، عدد الفشل اللي السطر بيقوله)."""
    fails: set[tuple[str, str]] = set()
    for line in text.splitlines():
        m = FAIL_LINE.search(line)
        if m:
            fails.add((m.group(1), m.group(2).strip()))
    saw = bool(SUMMARY.search(text))
    count = 0
    for line in text.splitlines():
        m = SUMMARY_COUNT.search(line)
        if m:
            count = int(m.group("failed"))
    return fails, saw, count


def budget_at_ref(ref: str, rel_path: str) -> int | None:
    """سقف الفشل عند مرجع git (زي origin/main). None لو الملف مش موجود."""
    try:
        out = subprocess.run(
            ["git", "show", f"{ref}:{rel_path}"],
            capture_output=True, text=True, timeout=15,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if out.returncode != 0 or not out.stdout.strip():
        return None
    try:
        return int(out.stdout.strip().split()[0])
    except (ValueError, IndexError):
        return None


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
        # سبب السطر مكتوب بعده بعد « ## » (زي:  ## عيلة البيسلاين · بيتشال ٣ يناير).
        # العلامة « ## » مش « # » عشان أسماء تستات فيها لون زي «#0B141A» متتقصّش.
        # السبب بيتشال قبل المطابقة، عشان مايبقاش جزء من اسم التست.
        if " ## " in name:
            name = name.split(" ## ", 1)[0].strip()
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
    ap.add_argument(
        "--allow-wildcard",
        action="store_true",
        help="اسمح بالوايلدكارد (ملف :: *). الافتراضي ممنوع: بيعدّي أي فشل في الملف.",
    )
    ap.add_argument(
        "--budget-file",
        default=".github/test_failures_budget.txt",
        help="سقف عدد الفشل المسموح: الفشل المعروف بيعدّي، بس عدده ما يزيدش.",
    )
    ap.add_argument(
        "--write-budget",
        action="store_true",
        help="لما العدد ينزل، اكتب الرقم الجديد في ملف السقف.",
    )
    args = ap.parse_args()

    log = Path(args.log)
    if not log.exists():
        print(f"FAIL: مفيش لوج على {log}. البوابة بتفشل مقفولة — مش بتعدّي.")
        return 1
    text = log.read_text(encoding="utf-8", errors="replace")

    fails, complete, failed_count = parse_log(text)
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

    known_hit = {(f, n) for (f, n) in fails if (f, n) in exact}
    wild_hit = {(f, n) for (f, n) in fails if (f, n) not in exact and f in wildcard}
    known_hit |= wild_hit
    new = sorted(fails - known_hit)
    stale = sorted(e for e in exact if e not in fails)

    # ===== سطر النتيجة بيقول فشل، واللوج مفيهوش سطور [E] =====
    #
    # لو أمر التست غيّر الـreporter (أو اللوج اتقطع)، `fails` بتطلع فاضية
    # والبوابة كانت بتطبع OK **رغم إن السطر النهائي بيقول «Some tests
    # failed»**. النهاردة test.yml بيستخدم compact، بس ده باب مفتوح.
    if complete and failed_count > 0 and not fails:
        print(f"\nFAIL: سطر النتيجة بيقول {failed_count} فشل، واللوج مفيهوش "
              f"ولا سطر [E]. البوابة مش شايفة الفشل — بتفشل مقفولة.")
        return 1
    if failed_count > 0 and failed_count != len(fails):
        print(f"\nتنبيه: سطر النتيجة بيقول {failed_count} فشل، واللوج فيه "
              f"{len(fails)} حالة بالاسم. الفرق مش مسجّل بالاسم.")

    print(f"فشل في الرن: {len(fails)} | معروف في القايمة: {len(known_hit)} | "
          f"جديد: {len(new)} | بقى يعدّي: {len(stale)}")

    if known_hit:
        print("\nفشل معروف (بيعدّي، مسجّل):")
        for f, n in sorted(known_hit):
            print(f"  ~ {f}{SEP}{n}")

    if wild_hit:
        print("\n⚠️ عدّى بالوايلدكارد (ملف :: *) — أسماء مش مسجّلة بالظبط:")
        for f, n in sorted(wild_hit):
            print(f"  ? {f}{SEP}{n}")
        if not args.allow_wildcard:
            print("\nFAIL: الوايلدكارد بيعدّي أي فشل في الملف من غير اسم. "
                  "سجّل الأسماء بالظبط، أو شغّل بـ--allow-wildcard لو ده مقصود.")
            return 1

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

    # ===== سقف العدد =====
    #
    # القايمة بتمنع «فشل جديد بالاسم»، بس من غير سقف على العدد كان ممكن
    # القايمة تكبر حالة ورا حالة (٣١٢ → ٣١٥ → ...) والباب يفضل مقفول
    # على نفس العدد من العيوب. السقف بيخلّي الاتجاه واحد: ينزل بس.
    budget_path = Path(args.budget_file)
    if not budget_path.exists():
        print(f"\nFAIL: مفيش ملف سقف على {budget_path}. البوابة بتفشل مقفولة.")
        return 1
    try:
        budget = int(budget_path.read_text(encoding="utf-8").strip().split()[0])
    except (ValueError, IndexError):
        print(f"\nFAIL: سقف الفشل في {budget_path} مش رقم. البوابة بتفشل مقفولة.")
        return 1

    # السقف ملف في الريبو: «بينزل بس» كانت اتفاق مش كود — أي كوميت يقدر
    # يرفعه. بنقارن بمرجع الأساس (origin/main) لو موجود في الشيك آوت.
    base_budget = budget_at_ref("origin/main", str(budget_path))
    if base_budget is None:
        print(f"\nتنبيه: مفيش {budget_path} على origin/main — مش قادر أتحقق "
              f"إن السقف ما اترفعش (محتاج fetch-depth: 0).")
    elif budget > base_budget:
        print(f"\nFAIL: السقف اترفع من {base_budget} لـ{budget}. "
              f"السقف بينزل بس — رفعه لازم يبقى قرار صريح مش كوميت.")
        return 1

    over_budget = len(fails) > budget
    print(f"\nسقف الفشل: {budget} | في الرن: {len(fails)}"
          + ("  🔴 فوق السقف" if over_budget else "  ✓ في السقف"))

    if new:
        print("\nFAIL: فيه فشل جديد برّا القايمة — البوابة بتفشل.")
        return 1
    if over_budget:
        print("\nFAIL: عدد الفشل زاد عن السقف — البوابة بتفشل. "
              "السقف بينزل بس؛ لو الزيادة دي معروفة ومقبولة لازم قرار صريح.")
        return 1

    if len(fails) < budget:
        print(f"\nتحسّن: العدد نزل من {budget} لـ{len(fails)}. "
              f"نزّل السقف في {budget_path} عشان ما يرجعش يعلى.")
        if args.write_budget:
            budget_path.write_text(f"{len(fails)}\n", encoding="utf-8")
            print(f"السقف اتكتب: {len(fails)}")

    print("\nOK: كل فشل في الرن مسجّل في القايمة، والعدد في السقف.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
