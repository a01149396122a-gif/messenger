#!/usr/bin/env python3
"""Compare Flutter compact test output with the checked-in failure baseline.

The check result and named failure diagnostics are printed to stdout and to
GITHUB_STEP_SUMMARY so a failed Actions run remains diagnosable without log access.
"""
from __future__ import annotations

import html
import os
import re
import sys
from pathlib import Path

BASE = Path(__file__).resolve().parent.parent / ".github" / "test_failures_baseline.txt"
LINE = re.compile(
    r"(?P<file>test/[A-Za-z0-9_./-]+\.dart):\s*(?P<name>.*?)\s+\[E\]"
)
# Final line emitted by `flutter test --reporter compact`.
SUMMARY = re.compile(
    r"(?:\d+:\d+ )?\+\d+(?: ~\d+)?(?: -\d+)?: "
    r"(?:All tests passed!|Some tests failed\.?)"
)
PROGRESS = re.compile(r"^(?:\d+:\d+\s+)?\+\d+(?:\s+~\d+)?(?:\s+-\d+)?:")
ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")

# These files run other test files in subprocesses, so their failures would be
# counted twice. Keep matching the existing baseline semantics.
RUNNER_FILES = {
    "test/audit/regression_all_test.dart",
}


def load_baselines() -> tuple[dict[str, int], dict[tuple[str, str], str]]:
    """Read legacy per-file counts plus exact named cases.

    `case | path | test name | reason` rows override file-level counts for
    that path. This lets us keep the older, incomplete count baseline for
    untouched files without hiding a new failing case in a migrated file.
    """
    file_counts: dict[str, int] = {}
    named_cases: dict[tuple[str, str], str] = {}
    for raw in BASE.read_text(encoding="utf-8").splitlines():
        raw = raw.strip()
        if not raw or raw.startswith("#"):
            continue
        if raw.casefold().startswith("case |"):
            parts = [part.strip() for part in raw.split("|", 3)]
            if len(parts) == 4 and parts[1].startswith("test/") and parts[2] and parts[3]:
                named_cases[(parts[1], parts[2])] = parts[3]
            continue
        parts = raw.split(None, 1)
        if len(parts) == 2 and parts[0].isdigit():
            file_counts[parts[1].strip()] = int(parts[0])
    return file_counts, named_cases


def parse_failed_tests(text: str) -> list[dict[str, str]]:
    """Extract each failing test marker and the nearby compact error detail."""
    failures: list[dict[str, str]] = []
    current: dict[str, object] | None = None

    def finish() -> None:
        nonlocal current
        if current is None:
            return
        details = current["details"]
        assert isinstance(details, list)
        clean = [ANSI.sub("", line).strip() for line in details if line.strip()]
        message = " | ".join(clean[:6])[:1200]
        if not message:
            message = "Flutter reported this test as failed; no detail lines appeared in the compact log."
        failures.append({
            "file": str(current["file"]),
            "name": str(current["name"]) or "(unnamed test)",
            "message": message,
        })
        current = None

    for raw in text.splitlines():
        line = ANSI.sub("", raw).rstrip()
        match = LINE.search(line)
        if match:
            finish()
            current = {
                "file": match.group("file"),
                "name": match.group("name").strip(),
                "details": [],
            }
            continue
        if current is None:
            continue
        if SUMMARY.search(line) or PROGRESS.match(line):
            finish()
            continue
        if line.strip():
            details = current["details"]
            assert isinstance(details, list)
            if len(details) < 12:
                details.append(line.strip())
    finish()
    return failures


def count_failures(text: str) -> dict[str, int]:
    counts: dict[str, int] = {}
    for item in parse_failed_tests(text):
        path = item["file"]
        if path in RUNNER_FILES:
            continue
        counts[path] = counts.get(path, 0) + 1
    return counts


def write_step_summary(markdown: str) -> None:
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as summary:
            summary.write(markdown.rstrip() + "\n")


def workflow_command_escape(value: str) -> str:
    return value.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def markdown_inline(value: str) -> str:
    value = value.replace("\r", " ").replace("\n", " ")
    return html.escape(value, quote=False).replace("|", "\\|").replace("`", "\\`")


def failure_rows(
    failures: list[dict[str, str]],
    file_baseline: dict[str, int],
    case_baseline: dict[tuple[str, str], str],
) -> list[str]:
    named_paths = {path for path, _name in case_baseline}
    rows: list[str] = []
    for item in failures:
        path = item["file"]
        case_key = (path, item["name"])
        if case_key in case_baseline:
            label = "NAMED BASELINE"
            reason = f" Baseline reason: {markdown_inline(case_baseline[case_key])}."
        elif path in named_paths:
            label = "NEW CASE"
            reason = ""
        else:
            label = "in legacy file baseline" if path in file_baseline else "NEW FILE"
            reason = ""
        rows.append(
            f"- **{label}** `{markdown_inline(item['name'])}` in "
            f"`{markdown_inline(path)}`: {markdown_inline(item['message'])}{reason}"
        )
    return rows


def report_only(text: str) -> int:
    """Write test names and messages from the runner step before it exits."""
    failures = parse_failed_tests(text)
    complete = bool(SUMMARY.search(text))
    failed = bool(re.search(r"Some tests failed\.?", text)) or bool(failures)
    result = "Flutter reported failing tests" if failed else "Flutter reported no failing tests"
    print(result)
    rows = [
        f"- `{markdown_inline(item['name'])}` in `{markdown_inline(item['file'])}`: "
        f"{markdown_inline(item['message'])}"
        for item in failures
    ]
    if rows:
        for row in rows:
            print(row)
        for item in failures[:20]:
            detail = workflow_command_escape(
                f"{item['name']} ({item['file']}): {item['message']}"
            )
            print(f"::error title=Flutter test failure::{detail}")
        if len(failures) > 20:
            print(f"More failing tests: {len(failures) - 20}; see step summary.")
    elif failed:
        print("Flutter marked the test suite failed, but no named [E] markers were found in the compact output.")
    if not complete:
        print(f"FAIL: no final Flutter test summary; log size {len(text)} characters.")
    summary = [
        "## Selected Flutter test run",
        "",
        f"**Result:** {result}",
        f"**Log complete:** {'yes' if complete else 'no'}.",
        "",
        "### Failing tests (name, file, nearby failure output)",
        *(rows or ["- None reported by the compact reporter."]),
    ]
    write_step_summary("\n".join(summary))
    return 0 if complete else 1


def main() -> int:
    text = (
        Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")
        if len(sys.argv) > 1
        else sys.stdin.read()
    )
    failures = parse_failed_tests(text)

    # An empty or truncated log must fail closed, with the last visible output
    # copied to both stdout and the run summary.
    if not SUMMARY.search(text):
        tail = [line for line in text.splitlines() if line.strip()][-6:]
        message = (
            "FAIL: log has no final Flutter test summary (+N ~N -N: ...); "
            f"the run was interrupted or did not finish. Log size: {len(text)} characters."
        )
        print(message)
        if tail:
            print("Last non-empty log lines (possible last test started):")
            for line in tail:
                print("  " + line)
        print("Hint: --timeout 60s makes a hung Flutter test fail by name.")
        print("::error title=Flutter test failure gate::" + workflow_command_escape(message))
        summary = ["## Flutter test failure gate", "", message, ""]
        summary.extend(f"  - `{line}`" for line in tail)
        write_step_summary("\n".join(summary))
        return 1

    file_baseline, case_baseline = load_baselines()
    now = count_failures(text)
    named_paths = {path for path, _name in case_baseline}

    # Keep file-count comparisons for unmigrated files. On named-case paths,
    # exact case names are authoritative so a new failure cannot hide behind
    # an unchanged count.
    legacy_baseline = {
        path: count for path, count in file_baseline.items() if path not in named_paths
    }
    legacy_now = {path: count for path, count in now.items() if path not in named_paths}
    new = sorted(path for path in legacy_now if path not in legacy_baseline)
    worse = sorted(
        (path, legacy_baseline[path], legacy_now[path])
        for path in legacy_now
        if path in legacy_baseline and legacy_now[path] > legacy_baseline[path]
    )
    better = sorted(
        (path, legacy_baseline[path], legacy_now[path])
        for path in legacy_now
        if path in legacy_baseline and legacy_now[path] < legacy_baseline[path]
    )
    current_cases = {
        (item["file"], item["name"])
        for item in failures
        if item["file"] not in RUNNER_FILES
    }
    new_cases = sorted(
        case for case in current_cases if case[0] in named_paths and case not in case_baseline
    )
    fixed_cases = sorted(case for case in case_baseline if case not in current_cases)

    rows = failure_rows(failures, file_baseline, case_baseline)
    print("Named failing tests:")
    if rows:
        for row in rows:
            print(row)
    else:
        print("  (none reported)")

    for path, was, is_now in worse:
        print(f"WORSE {path}: legacy baseline {was}, current {is_now}")
    for path in new:
        print(f"NEW FILE {path}: {legacy_now[path]} failures, not in legacy baseline")
    for path, name in new_cases:
        item = next(item for item in failures if item["file"] == path and item["name"] == name)
        print(f"NEW CASE {path} :: {name}: {item['message']}")
    for path, name in fixed_cases:
        print(f"FIXED CASE {path} :: {name} (consider updating the named baseline)")
    for path, was, is_now in better:
        print(f"BETTER {path}: legacy baseline {was}, current {is_now} (consider updating baseline)")

    print(f"Legacy baseline files={len(legacy_baseline)} failures={sum(legacy_baseline.values())}")
    print(f"Named baseline cases={len(case_baseline)} across {len(named_paths)} files")
    print(f"Current legacy files={len(legacy_now)} failures={sum(legacy_now.values())}")
    failed = bool(new or worse or new_cases)
    result = "FAIL: new failures or a higher count than baseline" if failed else "OK: no new failures"
    print(result)
    if failed:
        failing_paths = set(new) | {path for path, _, _ in worse} | {path for path, _name in new_cases}
        named = [item for item in failures if item["file"] in failing_paths]
        detail = "; ".join(
            f"{item['name']} ({item['file']}): {item['message']}" for item in named
        ) or result
        if len(detail) > 3500:
            detail = detail[:3500] + "… (see step summary for full list)"
        print("::error title=Flutter test failure gate::" + workflow_command_escape(detail))

    summary = [
        "## Flutter test failure gate",
        "",
        f"**Result:** {result}",
        f"**Legacy baseline:** {len(legacy_baseline)} files, {sum(legacy_baseline.values())} failures.",
        f"**Named case baseline:** {len(case_baseline)} cases across {len(named_paths)} files.",
        f"**Current legacy count:** {len(legacy_now)} files, {sum(legacy_now.values())} failures.",
        "",
        "### Failing tests (name, file, nearby failure output)",
        *(rows or ["- None reported by the compact reporter."]),
    ]
    if new or worse:
        summary.extend(["", "### Legacy baseline comparison"])
        summary.extend(f"- NEW FILE `{path}`: {legacy_now[path]} failures, not in baseline." for path in new)
        summary.extend(f"- WORSE `{path}`: legacy baseline {was}, current {is_now}." for path, was, is_now in worse)
    if new_cases:
        summary.extend(["", "### New failing cases"])
        summary.extend(
            f"- `{name}` in `{path}`: "
            + next(item["message"] for item in failures if item["file"] == path and item["name"] == name)
            for path, name in new_cases
        )
    if fixed_cases:
        summary.extend(["", "### Fixed named-baseline cases"])
        summary.extend(f"- `{name}` in `{path}` no longer fails." for path, name in fixed_cases)
    if better:
        summary.extend(["", "### Improved legacy counts"])
        summary.extend(f"- `{path}`: legacy baseline {was}, current {is_now}." for path, was, is_now in better)
    write_step_summary("\n".join(summary))
    return 1 if failed else 0


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--report-only":
        report_path = Path(sys.argv[2]) if len(sys.argv) > 2 else None
        if report_path is None:
            print("FAIL: --report-only requires a Flutter log path.")
            raise SystemExit(2)
        report_text = report_path.read_text(encoding="utf-8", errors="replace")
        raise SystemExit(report_only(report_text))
    raise SystemExit(main())
