#!/usr/bin/env python3
"""Verify changed PNG goldens select the Dart tests that reference them."""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path

FAST_TESTS = Path(__file__).resolve().parents[1] / "tool" / "fast_tests.py"


def git(root: Path, *args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=root, check=True, capture_output=True, text=True
    )
    return result.stdout.strip()


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="fast-golden-selector-") as temp:
        root = Path(temp)
        git(root, "init", "-q")
        git(root, "config", "user.name", "Golden Selector Test")
        git(root, "config", "user.email", "golden-selector@example.invalid")

        test_file = root / "test" / "qa_chatlist_menu_test.dart"
        test_file.parent.mkdir(parents=True)
        test_file.write_text(
            "testWidgets('menu', (tester) async {\n"
            "  await expectLater(find.byType(MaterialApp), "
            "matchesGoldenFile('shots/qa/chatlist_menu.png'));\n"
            "});\n",
            encoding="utf-8",
        )
        golden = root / "test" / "shots" / "qa" / "chatlist_menu.png"
        golden.parent.mkdir(parents=True)
        golden.write_bytes(b"same golden bytes")
        git(root, "add", "test")
        git(root, "commit", "-q", "-m", "baseline")
        base = git(root, "rev-parse", "HEAD")

        golden.unlink()
        git(root, "add", "-u", "test/shots/qa/chatlist_menu.png")
        git(root, "commit", "-q", "-m", "temporary deletion")
        golden.parent.mkdir(parents=True, exist_ok=True)
        golden.write_bytes(b"same golden bytes")
        git(root, "add", "test/shots/qa/chatlist_menu.png")
        git(root, "commit", "-q", "-m", "reasoned re-add")
        head = git(root, "rev-parse", "HEAD")

        output = root / "selected-tests.txt"
        mode = root / "selected-mode.txt"
        result = subprocess.run(
            [
                sys.executable,
                str(FAST_TESTS),
                "--base",
                base,
                "--head",
                head,
                "--out",
                str(output),
                "--mode-out",
                str(mode),
            ],
            cwd=root,
            capture_output=True,
            text=True,
        )
        if result.returncode != 0:
            raise AssertionError(f"selector failed:\n{result.stdout}\n{result.stderr}")
        selected = output.read_text(encoding="utf-8").splitlines()
        if mode.read_text(encoding="utf-8").strip() != "targeted":
            raise AssertionError(f"expected targeted mode, got {mode.read_text(encoding='utf-8')!r}")
        if selected != ["test/qa_chatlist_menu_test.dart"]:
            raise AssertionError(f"wrong selected tests: {selected!r}; output:\n{result.stdout}")
        if "test/shots/qa/chatlist_menu.png" in selected:
            raise AssertionError("selector passed a PNG path to flutter test")

    print("OK: a PNG touched in a delete/re-add range selects qa_chatlist_menu_test.dart, not the PNG.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
