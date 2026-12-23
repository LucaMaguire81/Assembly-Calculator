#!/usr/bin/env python3
"""Headless test runner for Assembly Calculator.

Runs src/calc.s under RARS for a table of inputs and compares stdout and the
process exit code against expected values computed independently in Python.
The run fails (non-zero exit) on any mismatch, timeout or coverage gap.

Usage:
    python3 tests/run_tests.py

Environment:
    JAVA    path to the java binary (default: "java" from PATH)
    RARS    path to the RARS jar (default: rars1_6.jar at the repo root)
    SOURCE  assembly file to test (default: src/calc.s); the RV32M variant is
            checked with SOURCE=src/calc_rv32m.s
"""
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = Path(os.environ.get("SOURCE", ROOT / "src" / "calc.s"))
RARS = Path(os.environ.get("RARS", ROOT / "rars1_6.jar"))
JAVA = os.environ.get("JAVA", "java")

# A hanging program must fail the run instead of hanging CI forever.
TIMEOUT_SECONDS = 60

# cases.py lives next to this script, so it is importable when the script runs.
from cases import CASES  # noqa: E402

TIMED_OUT = "<no output: timed out>"


def run_case(case):
    """Run one case and return (stdout, exit_code), or TIMED_OUT, None."""
    try:
        proc = subprocess.run(
            [JAVA, "-jar", str(RARS), "nc", "me", str(SOURCE)],
            input=case["input"],
            capture_output=True,
            text=True,
            timeout=TIMEOUT_SECONDS,
        )
    except subprocess.TimeoutExpired:
        return TIMED_OUT, None
    return proc.stdout, proc.returncode


def coverage_gaps(cases):
    """Report operations or exit codes the table does not exercise."""
    gaps = []
    # Successful cases must cover every supported operator; the probes for
    # invalid operators intentionally use other characters.
    ops = {c["input"].splitlines()[1] for c in cases if c["exit"] == 0}
    codes = {c["exit"] for c in cases}
    if ops != set("+-*/"):
        gaps.append(f"operators {sorted(ops)} do not cover + - * /")
    if codes != {0, 1, 2, 3, 4}:
        gaps.append(f"exit codes {sorted(codes)} do not cover 0 1 2 3 4")
    return gaps, ops, codes


def main():
    if not RARS.exists():
        sys.exit(f"RARS jar not found: {RARS} (set RARS or download it)")

    gaps, ops, codes = coverage_gaps(CASES)
    if gaps:
        for gap in gaps:
            print(f"[coverage gap] {gap}")
        return 1

    failures = 0
    for i, case in enumerate(CASES, 1):
        out, code = run_case(case)
        if out == case["stdout"] and code == case["exit"]:
            print(f"[ok]   case {i}")
            continue
        failures += 1
        print(f"[FAIL] case {i}: input={case['input']!r}")
        print(f"       expected stdout={case['stdout']!r} exit={case['exit']}")
        print(f"       actual   stdout={out!r} exit={code}")

    total = len(CASES)
    print(f"\n{total - failures}/{total} passed")
    print(f"coverage: operators {' '.join(sorted(ops))}, "
          f"exit codes {' '.join(str(c) for c in sorted(codes))}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
