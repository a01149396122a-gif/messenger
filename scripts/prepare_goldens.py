#!/usr/bin/env python3
"""Read and validate a golden-update request without executing its values."""
from __future__ import annotations

import glob
import os
from pathlib import Path

GENERIC_REASONS = {
    "update", "updated", "golden", "goldens", "golden update",
    "goldens update", "update goldens", "update golden images",
    "تحديث", "تحديث اللقطات", "تعديل اللقطات",
}


def parse_request() -> tuple[str, str]:
    if os.environ.get("EVENT_NAME") == "push":
        marker = Path(".goldens-trigger")
        if not marker.is_file():
            raise ValueError("ملف .goldens-trigger مطلوب لتشغيل push")
        lines = marker.read_text(encoding="utf-8").splitlines()
        if len(lines) != 2 or not lines[0].startswith("only:") or not lines[1].startswith("reason:"):
            raise ValueError(".goldens-trigger لازم يحتوي سطر only وسطر reason فقط")
        only = lines[0].partition(":")[2].strip()
        raw_reason = lines[1].partition(":")[2]
        if not only or not raw_reason.strip():
            raise ValueError("glob والسبب في .goldens-trigger مطلوبان")
    else:
        only = os.environ.get("DISPATCH_ONLY", "").strip()
        raw_reason = os.environ.get("DISPATCH_REASON", "")

    if any(ord(char) < 32 or ord(char) == 127 for char in raw_reason):
        raise ValueError("السبب لازم يكون سطرًا واحدًا")
    reason = " ".join(raw_reason.split())
    if len(reason) < 12 or reason.casefold() in GENERIC_REASONS:
        raise ValueError("السبب لازم يكون محددًا، ١٢ حرفًا على الأقل")
    return only, reason


def select_golden_tests(only: str) -> list[str]:
    test_root = Path("test").resolve()
    if only:
        pattern = Path(only)
        if not only.startswith("test/") or ".." in pattern.parts:
            raise ValueError("only لازم يكون glob داخل test/")
        candidates = sorted(glob.glob(only, recursive=True))
    else:
        # **مش `*_test.dart` بس.** فيه ملفات لقطات مسمّاة `*_shots.dart`
        # (qa_fix_shots · qa_list_shots · call_fixes_shots …) — `flutter test`
        # بيشغّلها عادي، لكن الوركفلو ماكانش بيولّدها، فلقطاتها تفضل من شجرة
        # قديمة والبوابة تفضل حمرا مهما ولّدنا. بنختار أي ملف `.dart` تحت
        # `test/` فيه `matchesGoldenFile`، والفلتر ده بيتطبق تحت على الكل.
        candidates = sorted(
            path.as_posix()
            for path in Path("test").rglob("*.dart")
            if path.is_file()
        )

    files: list[str] = []
    for name in candidates:
        path = Path(name)
        if not path.is_file() or path.suffix != ".dart":
            continue
        if not path.resolve().is_relative_to(test_root):
            continue
        if "matchesGoldenFile" in path.read_text(encoding="utf-8"):
            files.append(path.as_posix())
    if not files:
        raise ValueError("الـglob ماطابقش أي اختبار golden داخل test/")
    return files


def main() -> int:
    try:
        only, reason = parse_request()
        files = select_golden_tests(only)
    except (OSError, ValueError) as error:
        print(f"::error::{error}")
        return 1

    shot_list = Path(os.environ.get("SHOT_FILES_PATH", "/tmp/shot_files.txt"))
    shot_list.write_text("\n".join(files) + "\n", encoding="utf-8")
    output_path = Path(os.environ["GITHUB_OUTPUT"])
    with output_path.open("a", encoding="utf-8") as output:
        output.write(f"count={len(files)}\n")
        output.write(f"reason={reason}\n")
    print("\n".join(files))
    print(f"Validated a specific reason and selected {len(files)} golden test file(s).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
