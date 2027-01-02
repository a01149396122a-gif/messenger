#!/usr/bin/env python3
"""Self-test for the golden-update exception in agent_conflict_check.py."""
from __future__ import annotations

import os
import subprocess
import sys
import tempfile
from pathlib import Path

GUARD = Path(__file__).resolve().parents[1] / "scripts" / "agent_conflict_check.py"


def git(repo: Path, *args: str) -> str:
    result = subprocess.run(
        ["git", *args], cwd=repo, check=True, capture_output=True, text=True
    )
    return result.stdout.strip()


def run_case(message: str, expected: int, workflow_env: dict[str, str] | None = None) -> None:
    with tempfile.TemporaryDirectory(prefix="golden-guard-") as temp:
        repo = Path(temp)
        git(repo, "init", "-q")
        git(repo, "config", "user.name", "Golden Guard Test")
        git(repo, "config", "user.email", "golden-guard@example.invalid")
        image = repo / "test" / "shots" / "sample.png"
        image.parent.mkdir(parents=True)
        image.write_bytes(b"old golden")
        git(repo, "add", "test/shots/sample.png")
        git(repo, "commit", "-q", "-m", "baseline")
        base = git(repo, "rev-parse", "HEAD")

        image.write_bytes(b"new golden")
        git(repo, "add", "test/shots/sample.png")
        git(repo, "commit", "-q", "-m", message)

        env = os.environ.copy()
        for key in ("GITHUB_ACTOR", "GITHUB_WORKFLOW", "GITHUB_WORKFLOW_REF"):
            env.pop(key, None)
        if workflow_env:
            env.update(workflow_env)
        result = subprocess.run(
            [
                sys.executable,
                str(GUARD),
                "--base",
                base,
                "--head",
                "HEAD",
                "--no-cross-branch",
            ],
            cwd=repo,
            env=env,
            capture_output=True,
            text=True,
        )
        if result.returncode != expected:
            raise AssertionError(
                f"expected exit {expected}, got {result.returncode}\n"
                f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
            )


def run_added_case(message: str, expected: int) -> None:
    """لقطة **جديدة** (A): لازم تعدّي من غير `goldens-reason:`.

    العكس (لقطة موجودة اتعدّلت) بيتغطى في `run_case` — والاتنين لازم
    يفضلوا في الملف ده مع بعض، عشان أي تضييق للبوابة يبان لو كسر
    الحماية الأصلية.
    """
    with tempfile.TemporaryDirectory(prefix="golden-added-") as temp:
        repo = Path(temp)
        git(repo, "init", "-q")
        git(repo, "config", "user.name", "Golden Guard Test")
        git(repo, "config", "user.email", "golden-guard@example.invalid")
        (repo / "README.md").write_text("baseline\n", encoding="utf-8")
        git(repo, "add", "README.md")
        git(repo, "commit", "-q", "-m", "baseline")
        base = git(repo, "rev-parse", "HEAD")

        # لقطة جديدة خالص — مش موجودة في الـbase.
        image = repo / "test" / "shots" / "brand_new.png"
        image.parent.mkdir(parents=True)
        image.write_bytes(b"new golden")
        git(repo, "add", "test/shots/brand_new.png")
        git(repo, "commit", "-q", "-m", message)

        env = os.environ.copy()
        for key in ("GITHUB_ACTOR", "GITHUB_WORKFLOW", "GITHUB_WORKFLOW_REF"):
            env.pop(key, None)
        result = subprocess.run(
            [sys.executable, str(GUARD), "--base", base, "--head", "HEAD",
             "--no-cross-branch"],
            cwd=repo, env=env, capture_output=True, text=True,
        )
        if result.returncode != expected:
            raise AssertionError(
                f"expected exit {expected}, got {result.returncode}\n"
                f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
            )
        if expected == 0 and "golden ADDED" not in result.stdout:
            raise AssertionError(
                "الإعفاء لازم يبان في اللوج، مش يتخبى:\n" + result.stdout
            )


def run_file_reason_case(reason_line: str | None, expected: int) -> None:
    """سبب في `goldens_reason.txt` بدل رسالة الكوميت.

    [reason_line] = None يعني الملف مش موجود خالص.
    """
    with tempfile.TemporaryDirectory(prefix="golden-file-") as temp:
        repo = Path(temp)
        git(repo, "init", "-q")
        git(repo, "config", "user.name", "Golden Guard Test")
        git(repo, "config", "user.email", "golden-guard@example.invalid")
        image = repo / "test" / "shots" / "sample.png"
        image.parent.mkdir(parents=True)
        image.write_bytes(b"old golden")
        git(repo, "add", "test/shots/sample.png")
        git(repo, "commit", "-q", "-m", "baseline")
        base = git(repo, "rev-parse", "HEAD")

        image.write_bytes(b"new golden")
        git(repo, "add", "test/shots/sample.png")
        # رسالة الكوميت من غير أي سبب — الإعفاء لازم ييجي من الملف.
        git(repo, "commit", "-q", "-m", "test: change screenshot golden")

        if reason_line is not None:
            (repo / "goldens_reason.txt").write_text(
                "# سطر لكل لقطة: path | السبب\n" + reason_line + "\n",
                encoding="utf-8",
            )
            git(repo, "add", "goldens_reason.txt")
            git(repo, "commit", "-q", "-m", "goldens reason file")

        env = os.environ.copy()
        for key in ("GITHUB_ACTOR", "GITHUB_WORKFLOW", "GITHUB_WORKFLOW_REF"):
            env.pop(key, None)
        result = subprocess.run(
            [sys.executable, str(GUARD), "--base", base, "--head", "HEAD",
             "--no-cross-branch"],
            cwd=repo, env=env, capture_output=True, text=True,
        )
        if result.returncode != expected:
            raise AssertionError(
                f"expected exit {expected}, got {result.returncode}\n"
                f"stdout:\n{result.stdout}\nstderr:\n{result.stderr}"
            )
        if expected == 0 and "goldens_reason.txt" not in result.stdout:
            raise AssertionError(
                "الإعفاء لازم يبان في اللوج باسم الملف:\n" + result.stdout
            )


def main() -> int:
    run_case("test: change screenshot golden", 1)
    run_case("test: change screenshot golden\n\ngoldens-reason: update", 1)
    run_case(
        "test: change screenshot golden\n\ngoldens-reason: menu popup spacing at 360dp",
        0,
    )
    run_case(
        "test: bot golden update",
        0,
        {
            "GITHUB_ACTOR": "github-actions[bot]",
            "GITHUB_WORKFLOW_REF": "owner/repo/.github/workflows/update-goldens.yml@refs/heads/main",
        },
    )
    run_case(
        "test: untrusted bot context",
        1,
        {
            "GITHUB_ACTOR": "github-actions[bot]",
            "GITHUB_WORKFLOW_REF": "owner/repo/.github/workflows/agent-guard.yml@refs/heads/main",
        },
    )
    # لقطة جديدة (A): تعدّي من غير سبب، والإعفاء بيبان في اللوج.
    run_added_case("test: add a new screenshot golden", 0)
    # ملف الأسباب: بديل رسالة الكوميت (سبب مسمّى في الريبو).
    run_file_reason_case(None, 1)
    run_file_reason_case("test/shots/sample.png | تحديث", 1)
    run_file_reason_case(
        "test/shots/sample.png | الحلقة اتصلحت على ٣٩٠ واللقطة اتولّدت من جديد",
        0,
    )
    # النمط لازم يطابق المسار نفسه، مش أي مسار.
    run_file_reason_case(
        "test/shots/other.png | سبب طويل ومسمّى للقطة تانية خالص", 1
    )
    print(
        "OK: golden guard rejects missing/generic reasons on MODIFIED goldens, "
        "still fails on a modified golden, and lets a NEW golden (A) through "
        "with a visible log line."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
