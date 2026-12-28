#!/usr/bin/env python3
"""Regression tests for CI gate diagnostics, runnable with Python alone."""
from __future__ import annotations

import contextlib
import importlib.util
import io
import os
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


gate = load_module("test_failures_gate", ROOT / "tool/test_failures_gate.py")
log = """00:00 +0: loading test/sample_test.dart
00:01 +0 -1: test/sample_test.dart: search returns matching chats [E]
Expected: <1>
  Actual: <0>
Which: differs.
00:01 +1 -1: Some tests failed.
"""
failures = gate.parse_failed_tests(log)
assert len(failures) == 1, failures
assert failures[0]["file"] == "test/sample_test.dart", failures
assert failures[0]["name"] == "search returns matching chats", failures
assert "Expected: <1>" in failures[0]["message"], failures
assert gate.count_failures(log) == {"test/sample_test.dart": 1}

with tempfile.TemporaryDirectory() as temp:
    summary_path = Path(temp) / "runner-summary.md"
    previous = os.environ.get("GITHUB_STEP_SUMMARY")
    os.environ["GITHUB_STEP_SUMMARY"] = str(summary_path)
    output = io.StringIO()
    try:
        with contextlib.redirect_stdout(output):
            assert gate.report_only(log) == 0
    finally:
        if previous is None:
            os.environ.pop("GITHUB_STEP_SUMMARY", None)
        else:
            os.environ["GITHUB_STEP_SUMMARY"] = previous
    assert "::error" in output.getvalue()
    assert "search returns matching chats" in output.getvalue()
    runner_report = summary_path.read_text(encoding="utf-8")
    assert "search returns matching chats" in runner_report and "Expected: &lt;1&gt;" in runner_report

with tempfile.TemporaryDirectory() as temp:
    temp_dir = Path(temp)
    baseline = temp_dir / "baseline.txt"
    baseline.write_text("0 test/sample_test.dart\n", encoding="utf-8")
    log_path = temp_dir / "compact.log"
    log_path.write_text(log, encoding="utf-8")
    summary_path = temp_dir / "summary.md"
    old_base = gate.BASE
    old_argv = sys.argv[:]
    old_summary = os.environ.get("GITHUB_STEP_SUMMARY")
    gate.BASE = baseline
    sys.argv = [str(ROOT / "tool/test_failures_gate.py"), str(log_path)]
    os.environ["GITHUB_STEP_SUMMARY"] = str(summary_path)
    output = io.StringIO()
    try:
        with contextlib.redirect_stdout(output):
            assert gate.main() == 1
    finally:
        gate.BASE = old_base
        sys.argv = old_argv
        if old_summary is None:
            os.environ.pop("GITHUB_STEP_SUMMARY", None)
        else:
            os.environ["GITHUB_STEP_SUMMARY"] = old_summary
    printed = output.getvalue()
    assert "::error" in printed and "search returns matching chats" in printed, printed
    assert "Expected: <1>" in printed, printed
    report = summary_path.read_text(encoding="utf-8")
    assert "search returns matching chats" in report and "Expected: &lt;1&gt;" in report, report

with tempfile.TemporaryDirectory() as temp:
    temp_dir = Path(temp)
    baseline = temp_dir / "baseline.txt"
    baseline.write_text(
        "0 test/sample_test.dart\n"
        "case | test/sample_test.dart | search returns matching chats | A known baseline assertion.\n",
        encoding="utf-8",
    )
    log_path = temp_dir / "compact.log"
    log_path.write_text(log, encoding="utf-8")
    summary_path = temp_dir / "summary.md"
    old_base = gate.BASE
    old_argv = sys.argv[:]
    old_summary = os.environ.get("GITHUB_STEP_SUMMARY")
    gate.BASE = baseline
    sys.argv = [str(ROOT / "tool/test_failures_gate.py"), str(log_path)]
    os.environ["GITHUB_STEP_SUMMARY"] = str(summary_path)
    output = io.StringIO()
    try:
        with contextlib.redirect_stdout(output):
            assert gate.main() == 0
        assert "NAMED BASELINE" in output.getvalue()
        assert "A known baseline assertion." in output.getvalue()

        log_path.write_text(log.replace("search returns matching chats", "a different failing case"), encoding="utf-8")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            assert gate.main() == 1
        assert "NEW CASE" in output.getvalue()
    finally:
        gate.BASE = old_base
        sys.argv = old_argv
        if old_summary is None:
            os.environ.pop("GITHUB_STEP_SUMMARY", None)
        else:
            os.environ["GITHUB_STEP_SUMMARY"] = old_summary

conflict = load_module("agent_conflict_check", ROOT / "scripts/agent_conflict_check.py")
sql = load_module("verify_sql_patches", ROOT / "scripts/verify_sql_patches.py")
quality = load_module("test_quality_scan", ROOT / "tool/test_quality_scan.py")

with tempfile.TemporaryDirectory() as temp:
    summary = Path(temp) / "summary.md"
    previous = os.environ.get("GITHUB_STEP_SUMMARY")
    os.environ["GITHUB_STEP_SUMMARY"] = str(summary)
    try:
        gate.write_step_summary("## Flutter test failure gate\n\n- Named failure")
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            assert conflict.report_gate(["conflict detail"], [], "OK") == 1
        assert "::error" in output.getvalue() and "conflict detail" in output.getvalue()
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            assert sql.report_gate(["SQL detail"], []) == 1
        assert "::error" in output.getvalue() and "SQL detail" in output.getvalue()
        quality.write_step_summary("Test-quality scan", ["scan detail"])
    finally:
        if previous is None:
            os.environ.pop("GITHUB_STEP_SUMMARY", None)
        else:
            os.environ["GITHUB_STEP_SUMMARY"] = previous
    contents = summary.read_text(encoding="utf-8")
    for expected in ("Named failure", "conflict detail", "SQL detail", "scan detail"):
        assert expected in contents, (expected, contents)

print("OK: failure names/files/messages and test, quality, conflict, and SQL summaries are reported.")
