#!/usr/bin/env python3
"""Headless test runner for asm-calculator.

Runs src/calc.s under RARS for a table of inputs and compares stdout and the
process exit code against expected values computed independently in Python.

Usage:
    python3 tests/run_tests.py

Environment:
    JAVA   path to the java binary (default: "java" from PATH)
    RARS   path to the RARS jar (default: rars1_6.jar at the repo root)
"""
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "src" / "calc.s"
RARS = Path(os.environ.get("RARS", ROOT / "rars1_6.jar"))
JAVA = os.environ.get("JAVA", "java")

# cases.py lives next to this script, so it is importable when the script runs.
from cases import CASES  # noqa: E402


def run_case(case):
    """Run one case and return (stdout, exit_code) from RARS."""
    proc = subprocess.run(
        [JAVA, "-jar", str(RARS), "nc", "me", str(SOURCE)],
        input=case["input"],
        capture_output=True,
        text=True,
    )
    return proc.stdout, proc.returncode


def main():
    if not RARS.exists():
        sys.exit(f"RARS jar not found: {RARS} (set RARS or download it)")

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
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
