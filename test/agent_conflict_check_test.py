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
    print("OK: golden guard rejects missing/generic reasons and accepts specific workflow/reason authorization.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
