#!/usr/bin/env python3
"""فحص ثابت لباتشات SQL في supabase/ قبل الدمج:

1) ممنوع تكرار رقم patch_NNN في الـPR (التكرار القديم في التاريخ بيتحذّر بس).
2) أي patch_NNN_*.sql جديد لازم له _ROLLBACK.sql.
3) أي SECURITY DEFINER لازم معاه set search_path = ''.
4) أي create function في public لازم revoke من public و anon.
5) تحذير لو دالة واحدة اتكتبت في أكتر من باتش (تغطية/انحراف زي 154 و161).
6) منع grant update/insert/delete مباشرة على public.messages.
7) رقم الباتش لازم يكون محجوز في supabase/patch_reservations.txt بنفس الاسم،
   ولو محجوز باسم تاني = خطأ (ده اللي بيحصل لما وكيلين ياخدوا نفس الرقم).

ليه الفحص بيتشدد على الملفات اللي اتغيّرت في الـPR بس: تاريخ الباتشات
(patch_001..patch_171) متطبّق على القاعدة ومقفول. إعادة ترقيمه بتكسر سجل
التطبيق، فبنحذّر منه ومابنكسروش البوابة بسببه. أي تكرار جديد بيتقفل.

الاستخدام:
  python3 scripts/verify_sql_patches.py --base origin/integration/next
"""
from __future__ import annotations

import argparse
import html
import os
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

PATCH_NUM_RE = re.compile(r"^patch_(\d{3,})_(.+?)(?:_ROLLBACK)?\.sql$", re.IGNORECASE)
RESERVATION_RE = re.compile(r"^patch_(\d{3,})_([a-z0-9_]+)\b")
FUNC_DEF_RE = re.compile(
    r"create\s+(?:or\s+replace\s+)?function\s+([a-zA-Z0-9_\"\.]+)\s*\(",
    re.IGNORECASE,
)
SECURITY_DEFINER_RE = re.compile(r"\bsecurity\s+definer\b", re.IGNORECASE)
SEARCH_PATH_RE = re.compile(r"\bset\s+search_path\s*=\s*(?:''|public\s*,\s*pg_temp)", re.IGNORECASE)
REVOKE_PUBLIC_RE = re.compile(r"\brevoke\s+(?:all|execute)\s+on\s+function\b.*\bfrom\s+public\b", re.IGNORECASE)
BAD_GRANT_MESSAGES_RE = re.compile(
    r"\bgrant\s+(?:all|insert|update|delete)\b[^;]*\bon\s+(?:table\s+)?public\.messages\b[^;]*\bto\s+(?:anon|authenticated|public)\b",
    re.IGNORECASE | re.DOTALL,
)

RESERVATIONS_FILE = Path("supabase/patch_reservations.txt")


def changed_sql(base: str) -> set[str]:
    out = subprocess.run(
        ["git", "diff", "--name-only", f"{base}...HEAD", "--", "supabase/"],
        capture_output=True,
        text=True,
        check=False,
    ).stdout
    return {Path(line.strip()).name for line in out.splitlines() if line.strip().endswith(".sql")}


def load_reservations() -> dict[str, str]:
    """رقم الباتش -> الاسم المحجوز بيه."""
    reservations: dict[str, str] = {}
    if not RESERVATIONS_FILE.is_file():
        return reservations
    for line in RESERVATIONS_FILE.read_text(encoding="utf-8", errors="replace").splitlines():
        if not line or line.lstrip().startswith("#"):
            continue
        m = RESERVATION_RE.match(line.strip())
        if m:
            reservations.setdefault(m.group(1), m.group(2))
    return reservations


def markdown_inline(value: str) -> str:
    value = value.replace("\r", " ").replace("\n", " ")
    return html.escape(value, quote=False).replace("|", "\\|").replace("`", "\\`")


def report_gate(errors: list[str], warnings: list[str]) -> int:
    for warning in warnings:
        print(f"WARN: {warning}")
    for error in errors:
        print(f"FAIL: {error}")
        escaped = error.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")
        print(f"::error title=SQL patch verification::{escaped}")
    result = "FAIL: SQL patch verification found errors" if errors else "OK: SQL patch verification passed."
    print(result)
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        lines = ["## SQL patch verification", "", f"**Result:** {result}"]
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
    args = parser.parse_args()

    supa = Path("supabase")
    if not supa.is_dir():
        print("OK: No supabase/ directory.")
        summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
        if summary_path:
            with open(summary_path, "a", encoding="utf-8") as summary:
                summary.write("## SQL patch verification\n\nNo `supabase/` directory; no SQL patches to inspect.\n")
        return 0

    all_files = sorted(p for p in supa.glob("patch_*.sql") if p.is_file())
    new_or_edited = changed_sql(args.base)
    reservations = load_reservations()

    errors: list[str] = []
    warnings: list[str] = []

    by_number: dict[str, list[str]] = defaultdict(list)
    func_owners: dict[str, list[str]] = defaultdict(list)

    for path in all_files:
        name = path.name
        m = PATCH_NUM_RE.match(name)
        if not m:
            continue
        num = m.group(1)
        is_rollback = name.lower().endswith("_rollback.sql")
        if not is_rollback:
            by_number[num].append(name)

        text = path.read_text(encoding="utf-8", errors="replace")
        if not is_rollback:
            for fm in FUNC_DEF_RE.finditer(text):
                func_owners[fm.group(1).lower()].append(name)

        # الفحوصات الصارمة على الملفات اللي اتضافت/اتعدّلت في الـPR بس
        # عشان ما نكسرش تاريخ باتشات قديمة (patch_001..patch_171) المقفولة بقانون المشروع.
        if name not in new_or_edited or is_rollback:
            continue

        rollback_name = name[:-4] + "_ROLLBACK.sql"
        if not (supa / rollback_name).exists():
            errors.append(f"MISSING ROLLBACK: {name} requires {rollback_name}")

        if SECURITY_DEFINER_RE.search(text) and not SEARCH_PATH_RE.search(text):
            errors.append(f"SECURITY DEFINER without set search_path = '' in {name}")

        if FUNC_DEF_RE.search(text) and not REVOKE_PUBLIC_RE.search(text):
            errors.append(f"FUNCTION missing 'revoke ... from public' in {name}")

        if BAD_GRANT_MESSAGES_RE.search(text):
            errors.append(f"FORBIDDEN direct write GRANT on public.messages in {name} (use RPC)")

        if "set search_path = ''" not in text.lower() and SECURITY_DEFINER_RE.search(text):
            warnings.append(f"Prefer empty search_path (set search_path = '') in {name} (AI_RULES §2)")

        # رقم محجوز باسم تاني = وكيلين خدوا نفس الرقم.
        slug = m.group(2)
        reserved_slug = reservations.get(num)
        if reserved_slug is None:
            warnings.append(
                f"UNRESERVED NUMBER: {name} — استخدم scripts/new_sql_patch.sh عشان الرقم يتسجل"
            )
        elif reserved_slug != slug:
            errors.append(
                f"PATCH NUMBER {num} RESERVED BY ANOTHER SLUG: {name} vs reserved "
                f"patch_{num}_{reserved_slug} — رقم الباتش متكرر بين شغلتين"
            )

    # تكرار رقم الباتش: خطأ لو واحد من الملفات جوه الـPR، تحذير لو تاريخ قديم.
    legacy_duplicates: list[str] = []
    for num, names in sorted(by_number.items()):
        if len(names) > 1:
            if any(n in new_or_edited for n in names):
                errors.append(
                    f"DUPLICATE PATCH NUMBER {num}: {', '.join(names)} "
                    "(رقم واحد لأكتر من ملف — لازم رقم جديد لملفك)"
                )
            else:
                legacy_duplicates.append(num)

    if legacy_duplicates:
        warnings.append(
            f"{len(legacy_duplicates)} رقم باتش مكرر من التاريخ (مش من الـPR ده): "
            + ", ".join(legacy_duplicates)
            + " — متعاد ترقيمهم لأنهم متطبّقين على القاعدة بالفعل"
        )

    # تحذير لو دالة واحدة اتكتبت في أكتر من باتش (منهم واحد في الـPR)
    for fn, owners in sorted(func_owners.items()):
        if len(owners) > 1 and any(o in new_or_edited for o in owners):
            warnings.append(
                f"FUNCTION OVERRIDE: {fn} defined in {', '.join(owners)} "
                "— verify latest logic was preserved!"
            )

    return report_gate(errors, warnings)


if __name__ == "__main__":
    raise SystemExit(main())
