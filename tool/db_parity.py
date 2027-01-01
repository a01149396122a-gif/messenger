#!/usr/bin/env python3
"""حارس تطابق الدوال بين القاعدة الحيّة والريبو.

بياخد ملف TSV فيه (اسم الدالة، جسمها المطبَّع) من `pg_proc`، ويدوّر على كل
دالة في ملفات `supabase/patch_*.sql`.

ليه مطبَّع مش نصي: الجسم الحيّ بيرجع من `pg_get_functiondef` بمسافات
و`search_path` مختلفين عن الملف اللي كتبه المطوّر، فالمقارنة الحرفية بتفشل
دايمًا. بنشيل التعليقات وبنوحّد المسافات وبنقارن.

الاستخدام: python3 tool/db_parity.py live.tsv supabase/
الخروج: 0 = تمام، 1 = فيه فروق، 2 = مدخلات ناقصة.
"""
from __future__ import annotations

import pathlib
import re
import sys

_COMMENT_LINE = re.compile(r"--[^\n]*")
_COMMENT_BLOCK = re.compile(r"/\*.*?\*/", re.S)
_SPACE = re.compile(r"\s+")


def normalize(text: str) -> str:
    text = _COMMENT_BLOCK.sub(" ", text)
    text = _COMMENT_LINE.sub(" ", text)
    text = text.replace("\u00a0", " ")
    return _SPACE.sub(" ", text).strip().lower()


def defines(text: str, name: str) -> bool:
    """هل الملف ده بيعرّف الدالة [name]؟ (create/replace function ...)"""
    pattern = r"function\s+(?:public\.)?\"?" + re.escape(name.lower()) + r"\"?\s*\("
    return re.search(pattern, text) is not None


def main() -> int:
    if len(sys.argv) < 3:
        print("الاستخدام: db_parity.py live.tsv supabase/")
        return 2
    live_path = pathlib.Path(sys.argv[1])
    sql_dir = pathlib.Path(sys.argv[2])
    if not live_path.exists():
        print(f"::error::مفيش ملف دوال حيّة: {live_path}")
        return 2
    # كل ملفات SQL في supabase/ — مش `patch_*.sql` بس: مخطط الأساس
    # (`000a_schema.sql`) بيعرّف دوال أساسية زي `chat_role` و`is_verified`،
    # والاقتصار على الباتشات كان بيطلعها «ناقصة» وهي موجودة.
    patches = []
    for path in sorted(sql_dir.glob("*.sql")):
        patches.append((path.name, normalize(path.read_text(encoding="utf-8"))))
    if not patches:
        print(f"::error::مفيش ملفات SQL في {sql_dir}")
        return 2

    rows = []
    for line in live_path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        parts = line.split("\t")
        if len(parts) < 2:
            continue
        rows.append((parts[0].strip(), normalize("\t".join(parts[1:]))))

    ok = 0
    missing = []
    mismatch = []
    for name, body in rows:
        definers = [(n, t) for n, t in patches if defines(t, name)]
        if not definers:
            missing.append(name)
            continue
        if any(body and body in text for _, text in definers):
            ok += 1
        else:
            mismatch.append((name, [n for n, _ in definers]))

    print(f"دوال في public على القاعدة: {len(rows)}")
    print(f"متطابقة: {ok}")
    print(f"من غير تعريف في الريبو: {len(missing)}")
    print(f"تعريفها في الريبو مختلف عن اللايف: {len(mismatch)}")

    if missing:
        print("\n--- من غير تعريف في الريبو ---")
        for name in missing[:80]:
            print(f"  {name}")
        if len(missing) > 80:
            print(f"  … و{len(missing) - 80} غيرهم")
    if mismatch:
        print("\n--- الجسم الحيّ مختلف عن الملف ---")
        for name, files in mismatch[:80]:
            print(f"  {name}  ← {', '.join(files[:3])}")
        if len(mismatch) > 80:
            print(f"  … و{len(mismatch) - 80} غيرهم")

    if missing or mismatch:
        print("\n::error::القاعدة الحيّة فيها حاجة مش في الريبو — الفرع مش مصدر الحقيقة")
        return 1
    print("\nتمام: كل دوال public في القاعدة معرّفة في الريبو بنفس الجسم.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
