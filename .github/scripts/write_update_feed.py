#!/usr/bin/env python3
"""يكتب update.json (فيد التحديث داخل التطبيق) بعد التحقق من اللينك.

ليه السكربت ده موجود: `update.json` كان واقف على بيلد ٢٠٨ وإحنا على ٣٣٦،
ولينكه كان بيشاور على ريبو تاني (`messenger` مش `messenger-releases`)
وباسم ملف مختلف. يعني اللي عنده التطبيق كان بياخد نسخة أقدم.

الأمان: مفيش كتابة غير لما:
  ١. `UPDATE_FEED=1` في متغيّرات الريبو (الافتراضي مقفول).
  ٢. اللينك بيرد 200 **والحجم مطابق** لحجم الـAPK اللي اتبنى.

الاستخدام:
  python3 .github/scripts/write_update_feed.py --build 336 --size 26296318 \
      [--dry-run] [--notes "..."] [--min-supported 1]
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import urllib.request

RELEASES_REPO = "a01149396122a-gif/messenger-releases"
ASSET_TEMPLATE = "messenger-0.3.150.{build}-arm64-v8a.apk"
VERSION_PREFIX = "0.3.150"


def asset_url(build: int) -> str:
    return (
        f"https://github.com/{RELEASES_REPO}/releases/download/"
        f"v{VERSION_PREFIX}.{build}/{ASSET_TEMPLATE.format(build=build)}"
    )


def payload(build: int, notes: str, min_supported: int) -> dict:
    return {
        "latest_build": build,
        "latest_version": f"{VERSION_PREFIX}+{build}",
        "download_url": asset_url(build),
        "release_notes": notes,
        "min_supported_build": min_supported,
    }


def head(url: str) -> tuple[int, int]:
    """يرجّع (status, content_length). content_length = -1 لو مش معروف."""
    req = urllib.request.Request(url, method="HEAD")
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.status, int(resp.headers.get("Content-Length") or -1)
    except urllib.error.HTTPError as exc:  # type: ignore[attr-defined]
        return exc.code, -1
    except Exception:  # noqa: BLE001
        return 0, -1


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--build", type=int, required=True)
    ap.add_argument("--size", type=int, required=True, help="حجم الـAPK بالبايت")
    ap.add_argument("--notes", default="")
    ap.add_argument("--min-supported", type=int, default=1)
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    url = asset_url(args.build)
    status, length = head(url)
    print(f"HEAD {url}\n  -> status={status} length={length} expected={args.size}")

    problems: list[str] = []
    if status != 200:
        problems.append(f"اللينك مش بيرد 200 (رد {status})")
    if length != args.size:
        problems.append(f"الحجم مش مطابق ({length} != {args.size})")
    if problems:
        print("مش هكتب update.json:")
        for problem in problems:
            print("  - " + problem)
        return 1

    doc = payload(args.build, args.notes, args.min_supported)
    text = json.dumps(doc, ensure_ascii=False, indent=2) + "\n"

    if args.dry_run:
        print("--- dry-run: الملف اللي كان هيتكتب ---")
        print(text, end="")
        return 0

    if os.environ.get("UPDATE_FEED") != "1":
        print("UPDATE_FEED مش مفتوح (=1) — مفيش كتابة. الفيد مقفول بالطلب.")
        return 2

    out = os.environ.get("UPDATE_FEED_PATH", "update.json")
    with open(out, "w", encoding="utf-8") as fh:
        fh.write(text)
    print(f"كتبت {out}:\n{text}", end="")
    return 0


if __name__ == "__main__":
    sys.exit(main())
