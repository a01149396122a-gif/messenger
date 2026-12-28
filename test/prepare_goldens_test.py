#!/usr/bin/env python3
"""Self-test for .goldens-trigger parsing and golden test selection."""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path

PREPARE = Path(__file__).resolve().parents[1] / "scripts" / "prepare_goldens.py"


def run_case(
    *, event: str, marker: str | None = None, only: str = "", reason: str = "", expected: int
) -> tuple[str, str]:
    with tempfile.TemporaryDirectory(prefix="golden-request-test-") as temp:
        root = Path(temp)
        test = root / "test" / "qa_chatlist_menu_test.dart"
        test.parent.mkdir(parents=True)
        test.write_text("expectLater(find, matchesGoldenFile('shots/menu.png'));\n", encoding="utf-8")
        output = root / "github-output.txt"
        files = root / "shot-files.txt"
        if marker is not None:
            (root / ".goldens-trigger").write_text(marker, encoding="utf-8")
        env = os.environ.copy()
        env.update(
            EVENT_NAME=event,
            DISPATCH_ONLY=only,
            DISPATCH_REASON=reason,
            GITHUB_OUTPUT=str(output),
            SHOT_FILES_PATH=str(files),
        )
        result = subprocess.run(
            [sys.executable, str(PREPARE)], cwd=root, env=env, capture_output=True, text=True
        )
        if result.returncode != expected:
            raise AssertionError(
                f"expected exit {expected}, got {result.returncode}\n"
                f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
            )
        return files.read_text(encoding="utf-8") if files.exists() else "", output.read_text(encoding="utf-8") if output.exists() else ""


def main() -> int:
    selected, result = run_case(
        event="push",
        marker="only: test/qa_chatlist_menu_test.dart\nreason: refresh chat-list menu goldens for the 360dp layout\n",
        expected=0,
    )
    assert selected == "test/qa_chatlist_menu_test.dart\n"
    assert "reason=refresh chat-list menu goldens for the 360dp layout\n" in result

    run_case(event="push", marker="", expected=1)
    run_case(event="push", marker="only: test/*.dart\nreason: update\n", expected=1)
    run_case(
        event="workflow_dispatch",
        only="test/qa_chatlist_menu_test.dart",
        reason="refresh chat-list menu goldens for the 360dp layout",
        expected=0,
    )
    print("OK: marker and dispatch requests validate reasons and select golden tests.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
