#!/usr/bin/env python3
"""إثبات آلي إن كل تست عيب بيفشل فعلًا قبل الإصلاح.

لكل زوج في test/mutation/pairs.json:
  ١. يطبّق الـpatch العكسي (بيرجّع السلوك القديم).
  ٢. يشغّل التست بـ--reporter json ويتأكد إن testDone للاسم ده = failure.
     loadError أو مفيش testDone = inconclusive، مش نجاح.
  ٣. يرجّع lib/ (git checkout -- lib) ويشغّل تاني، ولازم ينجح.
  ٤. لو نجح والـpatch مطبّق → الزوج ضعيف: يتكتب في weak.txt.
  ٥. لو الـpatch مابقاش بيتطبق → «الزوج محتاج تحديث»، مش تعدية صامتة.

كل زوج بيتشغّل مرتين؛ النتيجة اللي بتختلف بين التشغيلين = flaky وبتخرج بره الحساب.
"""

from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PAIRS = ROOT / "test" / "mutation" / "pairs.json"
WEAK = ROOT / "test" / "mutation" / "weak.txt"
REPEATS = 2


def run(cmd: list[str], cwd: Path) -> subprocess.CompletedProcess:
    return subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True)


def apply_patch(path: str) -> tuple[bool, str]:
    proc = run(["git", "apply", "--check", path], ROOT)
    if proc.returncode != 0:
        return False, (proc.stderr or proc.stdout).strip()
    proc = run(["git", "apply", path], ROOT)
    if proc.returncode != 0:
        return False, (proc.stderr or proc.stdout).strip()
    return True, ""


def restore_lib() -> None:
    run(["git", "checkout", "--", "lib"], ROOT)


def run_test(test_file: str, test_name: str) -> str:
    """يرجّع 'failure' أو 'success' أو 'loadError' أو 'missing'."""
    proc = run(
        [
            "flutter",
            "test",
            test_file,
            "--plain-name",
            test_name,
            "--reporter",
            "json",
            "--no-pub",
        ],
        ROOT,
    )
    saw_load_error = False
    names: dict[int, str] = {}
    wanted = " ".join(test_name.split())
    for line in proc.stdout.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            event = json.loads(line)
        except json.JSONDecodeError:
            continue
        kind = event.get("type")
        if kind == "testStart":
            test = event.get("test") or {}
            names[test.get("id")] = " ".join((test.get("name") or "").split())
            continue
        if kind == "error" and event.get("testID") is None:
            saw_load_error = True
            continue
        if kind != "testDone":
            continue
        if event.get("hidden"):
            continue  # «loading <file>» واخواتها — مش تست حقيقي
        if event.get("skipped"):
            continue
        name = names.get(event.get("testID"), "")
        if name.startswith("loading "):
            continue
        if name != wanted:
            continue  # مش التست اللي بنقيسه
        result = event.get("result")
        if result in ("failure", "error"):
            return "failure"
        if result == "success":
            return "success"
    if saw_load_error:
        return "loadError"
    return "missing"


def main() -> int:
    data = json.loads(PAIRS.read_text(encoding="utf-8"))
    pairs = data.get("pairs", [])
    if not pairs:
        print("مفيش أزواج في pairs.json — مفيش حاجة تتشغّل.")
        return 1

    weak: list[str] = []
    needs_update: list[str] = []
    flaky: list[str] = []
    broken: list[str] = []
    ok: list[str] = []

    for pair in pairs:
        pid = pair["id"]
        print(f"\n===== {pid}")
        outcomes = []
        for attempt in range(REPEATS):
            applied, err = apply_patch(pair["patch"])
            if not applied:
                needs_update.append(f"{pid}: الـpatch مابقاش بيتطبق — {err.splitlines()[:1]}")
                outcomes.append("patch-missing")
                restore_lib()
                break
            with_patch = run_test(pair["test_file"], pair["test_name"])
            restore_lib()
            without_patch = run_test(pair["test_file"], pair["test_name"])
            print(f"  محاولة {attempt + 1}: بالـpatch={with_patch} · من غير الـpatch={without_patch}")
            outcomes.append(f"{with_patch}/{without_patch}")

        if "patch-missing" in outcomes:
            continue
        unique = set(outcomes)
        if len(unique) > 1:
            flaky.append(f"{pid}: {outcomes}")
            continue
        result = outcomes[0]
        with_patch, without_patch = result.split("/")
        if without_patch != "success":
            broken.append(f"{pid}: التست مش ناجح على الكود الحالي ({without_patch})")
        elif with_patch == "failure":
            ok.append(pid)
        elif with_patch in ("loadError", "missing"):
            broken.append(f"{pid}: نتيجة غير حاسمة بالـpatch ({with_patch})")
        else:
            weak.append(f"{pid}: التست ناجح والـpatch مطبّق — مش بيمسك العيب")

    print("\n================ التقرير")
    print(f"أزواج سليمة: {len(ok)} — {', '.join(ok) or '—'}")
    if weak:
        WEAK.write_text("\n".join(weak) + "\n", encoding="utf-8")
        print(f"أزواج ضعيفة ({len(weak)}):")
        for item in weak:
            print("  ! " + item)
    elif WEAK.exists():
        WEAK.unlink()
    if needs_update:
        print(f"أزواج محتاجة تحديث ({len(needs_update)}):")
        for item in needs_update:
            print("  ~ " + item)
    if flaky:
        print(f"flaky خارج الحساب ({len(flaky)}):")
        for item in flaky:
            print("  ? " + item)
    if broken:
        print(f"مشاكل ({len(broken)}):")
        for item in broken:
            print("  x " + item)

    failed = bool(weak or needs_update or broken)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
