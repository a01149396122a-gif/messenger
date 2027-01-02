#!/usr/bin/env python3
"""حارس تطابق الدوال بين القاعدة الحيّة والريبو.

بياخد ملف TSV فيه (اسم الدالة، جسمها المطبَّع من `prosrc`)، ويقارنه بجسم كل
تعريف في ملفات `supabase/*.sql`.

ليه مطبَّع مش نصي: الجسم الحيّ بيرجع بمسافات وتعليقات مختلفة عن الملف،
فالمقارنة الحرفية بتفشل دايمًا. بنشيل التعليقات وبنوحّد المسافات وبنقارن.

الاستخدام: python3 tool/db_parity.py live.tsv supabase/ [--details]
الخروج: 0 = تمام، 1 = فيه فروق، 2 = مدخلات ناقصة.
"""
from __future__ import annotations

import pathlib
import re
import sys

_COMMENT_LINE = re.compile(r"--[^\n]*")
_COMMENT_BLOCK = re.compile(r"/\*.*?\*/", re.S)
_SPACE = re.compile(r"\s+")
# مسافة قبل/بعد قوس أو فاصلة مالهاش معنى في SQL، وبتخلّي `('a','b')`
# و`('a', 'b')` يبانوا مختلفين. بنشيلها من الطرفين قبل المقارنة.
_PUNCT_SPACE = re.compile(r"\s*([(),])\s*")
_DOLLAR = re.compile(r"\$\w*\$")


def normalize(text: str) -> str:
    text = _COMMENT_BLOCK.sub(" ", text)
    text = _COMMENT_LINE.sub(" ", text)
    text = text.replace("\u00a0", " ")
    text = _SPACE.sub(" ", text)
    text = _PUNCT_SPACE.sub(r"\1", text)
    return text.strip().lower()


def bodies_in(text: str, name: str) -> list[str]:
    """كل تعريفات الدالة [name] في نص SQL مطبَّع — الجسم بين علامتي $$."""
    pattern = re.compile(
        r"function\s+(?:public\.)?\"?" + re.escape(name) + r"\"?\s*\("
    )
    out: list[str] = []
    for m in pattern.finditer(text):
        rest = text[m.end():]
        dq = _DOLLAR.search(rest)
        if not dq:
            continue
        tag = dq.group(0)
        start = dq.end()
        end = rest.find(tag, start)
        if end == -1:
            continue
        body = rest[start:end].strip()
        if body:
            out.append(body)
    return out


def _common(a: str, b: str) -> int:
    n = min(len(a), len(b))
    i = 0
    while i < n and a[i] == b[i]:
        i += 1
    return i


def first_diff(live: str, file_body: str) -> tuple[int, str, str]:
    n = min(len(live), len(file_body))
    i = 0
    while i < n and live[i] == file_body[i]:
        i += 1
    start = max(0, i - 45)
    return i, live[start:i + 90], file_body[start:i + 90]


def main() -> int:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    details = "--details" in sys.argv
    if len(args) < 2:
        print("الاستخدام: db_parity.py live.tsv supabase/ [--details]")
        return 2
    live_path = pathlib.Path(args[0])
    sql_dir = pathlib.Path(args[1])
    if not live_path.exists():
        print(f"::error::مفيش ملف دوال حيّة: {live_path}")
        return 2

    # كل ملفات SQL في supabase/ — مش `patch_*.sql` بس: مخطط الأساس
    # (`000a_schema.sql`) بيعرّف دوال أساسية زي `chat_role` و`is_verified`.
    patches: list[tuple[str, str]] = []
    for path in sorted(sql_dir.glob("*.sql")):
        patches.append((path.name, normalize(path.read_text(encoding="utf-8"))))
    if not patches:
        print(f"::error::مفيش ملفات SQL في {sql_dir}")
        return 2

    rows: list[tuple[str, str]] = []
    for line in live_path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        parts = line.split("\t")
        if len(parts) < 2:
            continue
        rows.append((parts[0].strip(), normalize("\t".join(parts[1:]))))

    ok = 0
    missing: list[str] = []
    mismatch: list[tuple[str, list[tuple[str, str]]]] = []
    for name, body in rows:
        candidates = [(n, b) for n, text in patches for b in bodies_in(text, name)]
        if not candidates:
            missing.append(name)
            continue
        if any(body == b or b in body or body in b for _, b in candidates):
            ok += 1
        else:
            mismatch.append((name, candidates))

    print(f"دوال في public على القاعدة: {len(rows)}")
    print(f"متطابقة: {ok}")
    print(f"من غير تعريف في الريبو: {len(missing)}")
    print(f"تعريفها في الريبو مختلف عن اللايف: {len(mismatch)}")

    if missing:
        print("\n--- من غير تعريف في الريبو ---")
        for name in missing[:80]:
            print(f"  {name}")

    if mismatch:
        print("\n--- الجسم الحيّ مختلف عن الملف ---")
        for name, candidates in mismatch[:40]:
            files = sorted({n for n, _ in candidates})
            print(f"  {name}  ← {', '.join(files[:3])}")
            if not details:
                continue
            live_body = body_of(name, rows)
            # أقرب تعريف هو اللي أطول بادئة مشتركة مع الحيّ — مش أول ملف
            # بيعرّف الدالة (اللي ممكن يكون أقدم نسخة).
            file_name, file_body = max(
                candidates, key=lambda c: _common(live_body, c[1])
            )
            at, live_snip, file_snip = first_diff(live_body, file_body)
            print(f"      أقرب تعريف: {file_name}")
            print(f"      أول فرق عند الحرف {at}")
            print(f"      حيّ : …{live_snip}…")
            print(f"      ملف : …{file_snip}…")

    if missing or mismatch:
        print("\n::error::القاعدة الحيّة فيها حاجة مش مطابقة للريبو — الفرع مش مصدر الحقيقة")
        return 1
    print("\nتمام: كل دوال public في القاعدة معرّفة في الريبو بنفس الجسم.")
    return 0


def body_of(name: str, rows: list[tuple[str, str]]) -> str:
    for n, body in rows:
        if n == name:
            return body
    return ""


if __name__ == "__main__":
    raise SystemExit(main())
