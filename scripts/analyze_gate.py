#!/usr/bin/env python3
"""بوابة المحلّل: بتمنع زيادة التشخيصات على بازلاين مسجّل.

BUILD-009: كل الـworkflows كانت بتشغّل `flutter analyze` بأعلام متساهلة
(`--no-fatal-infos --no-fatal-warnings`)، فمفيش سقف مسجّل، وأي ملاحظة جديدة
بتغرق جوه الـ1908 وبتبان كأنها مش موجودة. البوابة دي بتشغّل المحلّل بالأعلام
الافتراضية، بتعدّ التشخيصات بنوعها، وبتقارنها بـ`scripts/analyze_baseline.json`.

الوضع التأسيسي: لو `baseline.total` بـnull، السكربت بيطبع الرقم المقاس
وبيعدّي مرة واحدة، عشان الرقم يتسجّل من CI نفسه بدل ما يتنقل بالكلام.
بعد كده أي أخطاء > `errors` أو إجمالي > `total` = فشل.

الاستخدام: python3 scripts/analyze_gate.py [--write-baseline]
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from pathlib import Path

BASELINE = Path("scripts/analyze_baseline.json")

_TOTAL = re.compile(r"(\d+)\s+issues?\s+found")
_CLEAN = re.compile(r"No issues found", re.IGNORECASE)
_SEV = re.compile(r"^\s*(error|warning|info)\s+•", re.MULTILINE)

# دين BUILD-021: Flutter 3.50 بيهلك `package:flutter/material.dart` لصالح
# `package:material_ui/material_ui.dart`. كل ملف تست بيستخدم `MaterialApp`
# بيضيف info واحد، فالعدّاد كان بيزيد ١ مع كل ملف تست جديد من غير أي عيب في
# الكود. بنحسبهم لوحدهم هنا وبنطبعهم في سطر مستقل — **ملفات `test/**` بس**،
# ومش بنلمس أي تشخيص تاني ولا أي عدّاد تاني.
_MATERIAL_DEP = re.compile(
    r"^\s*info\s+•\s+'package:flutter/material\.dart' is deprecated[^\n]*"
    r"•\s+(test/[^\s:•]+\.dart):\d+:\d+\s+•\s+deprecated_member_use\s*$",
    re.MULTILINE,
)


def run_analyze() -> str:
    proc = subprocess.run(
        ["flutter", "analyze", "--no-pub"],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        check=False,
    )
    return proc.stdout or ""


def counts(output: str) -> tuple[int, dict[str, int]]:
    if _CLEAN.search(output):
        total = 0
    else:
        found = _TOTAL.findall(output)
        if not found:
            print("::error::مش قادر أقرا رقم التشخيصات من ناتج flutter analyze.")
            print(output[-4000:])
            raise SystemExit(2)
        total = int(found[-1])
    sev = {"error": 0, "warning": 0, "info": 0}
    for name in _SEV.findall(output):
        sev[name] += 1
    material = _MATERIAL_DEP.findall(output)
    # التشخيصات دي بتتشال من العدّاد (وبس) وتتطبع في سطرها.
    total -= len(material)
    sev["info"] -= len(material)
    return total, sev, material


def main() -> int:
    write = "--write-baseline" in sys.argv
    output = run_analyze()
    total, sev, material = counts(output)

    base = {"total": None, "errors": 0, "warnings": None, "infos": None}
    if BASELINE.exists():
        base.update(json.loads(BASELINE.read_text(encoding="utf-8")))

    line = (
        f"analyze: total={total} errors={sev['error']} "
        f"warnings={sev['warning']} infos={sev['info']} "
        f"| baseline total={base.get('total')} errors={base.get('errors')}"
    )
    print(line)
    mat_line = (
        f"material-deprecation: {len(material)} ملف (دين BUILD-021)"
    )
    print(mat_line)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as fh:
            fh.write(f"\n```\n{line}\n{mat_line}\n```\n")

    if write:
        BASELINE.write_text(
            json.dumps(
                {
                    "total": total,
                    "errors": sev["error"],
                    "warnings": sev["warning"],
                    "infos": sev["info"],
                },
                ensure_ascii=False,
                indent=2,
            )
            + "\n",
            encoding="utf-8",
        )
        print(f"اتكتب البازلاين: {BASELINE}")
        return 0

    if base.get("total") is None:
        print("::warning::بازلاين المحلّل مش مسجّل لسه — الوضع التأسيسي. الرقم فوق ده هو اللي يتكتب في scripts/analyze_baseline.json.")
        return 0

    problems = []
    if sev["error"] > int(base.get("errors") or 0):
        problems.append(f"أخطاء {sev['error']} > {base.get('errors')}")
    if total > int(base["total"]):
        problems.append(f"إجمالي {total} > {base['total']}")
    if problems:
        print("::error::بوابة المحلّل: " + " · ".join(problems))
        # ناتج المحلّل مرتّب أبجديًا، فآخر ٨٠٠٠ حرف دايمًا `test/**` — وملفات
        # `lib/**` اللي فيها السبب بتتقص. الرن اللي فشل بـ+1 info كان مستحيل
        # يتشخّص من اللوج لهذا السبب بالظبط. فبنطبع lib/** كله لوحده.
        # الأخطاء نفسها كانت بتتقص من اللوج: البوابة بتقول «أخطاء ٢» وبتطبع
        # `lib/**` وآخر ٨٠٠٠ حرف بس، فأي خطأ في وسط ملفات `test/**` كان
        # بيختفي. السطر ده بيطبع كل سطر شدته error مهما كان مكانه.
        err_lines = [
            l for l in output.splitlines() if _SEV.match(l) and "error" in l
        ]
        if err_lines:
            print("--- أخطاء ---")
            print("\n".join(err_lines))
        lib_lines = [l for l in output.splitlines() if "lib/" in l and "•" in l]
        if lib_lines:
            print("--- lib/** ---")
            print("\n".join(lib_lines))
        print("--- آخر الناتج ---")
        print(output[-8000:])
        return 1

    print("بوابة المحلّل: تمام، مفيش زيادة على البازلاين.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
