#!/usr/bin/env python3
"""Measure executed instruction counts for the two implementations.

Runs RARS with the "ic" flag on src/calc.s (manual arithmetic) and on
src/calc_rv32m.s (hardware mul/div) for fixed inputs, then parses the
"basic instructions executed" count that RARS prints on stderr and prints a
markdown table. I/O and dispatch are identical in both files, so the
difference is the cost of the arithmetic itself.

Usage:
    python3 tests/measure.py

Environment:
    JAVA   path to the java binary (default: "java" from PATH)
    RARS   path to the RARS jar (default: rars1_6.jar at the repo root)
"""
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RARS = Path(os.environ.get("RARS", ROOT / "rars1_6.jar"))
JAVA = os.environ.get("JAVA", "java")

# Label, a, operator, b. Multiplication cost depends on how many bits are set
# in the multiplier, so it gets a sparse and a dense one; division always runs
# 32 restoring steps, so a second case only shows the quotient is irrelevant.
MEASUREMENTS = [
    ("addition", "1234567", "+", "7654321"),
    ("subtraction", "1234567", "-", "7654321"),
    ("multiplication (sparse multiplier)", "12345", "*", "6789"),
    ("multiplication (dense multiplier)", "2", "*", "1073741823"),
    ("division", "1234567890", "/", "98765"),
    ("division (quotient 2147483647)", "2147483647", "/", "1"),
]

IMPLEMENTATIONS = [
    ("Manual", "src/calc.s"),
    ("RV32M", "src/calc_rv32m.s"),
]


def instruction_count(stderr):
    """RARS prints the executed-instruction count as the last integer line."""
    for line in reversed(stderr.splitlines()):
        try:
            return int(line.strip())
        except ValueError:
            continue
    raise ValueError(f"no instruction count found in RARS stderr:\n{stderr}")


def measure(source, a, op, b):
    proc = subprocess.run(
        [JAVA, "-jar", str(RARS), "nc", "ic", "me", str(ROOT / source)],
        input=f"{a}\n{op}\n{b}\n",
        capture_output=True,
        text=True,
        timeout=60,
    )
    if proc.returncode != 0:
        raise SystemExit(f"{source} failed on {a} {op} {b}:\n{proc.stderr}")
    return instruction_count(proc.stderr)


def main():
    if not RARS.exists():
        sys.exit(f"RARS jar not found: {RARS} (set RARS or download it)")

    print("| Operation | Input | Manual | RV32M | Manual / RV32M |")
    print("| --- | --- | ---: | ---: | ---: |")
    for label, a, op, b in MEASUREMENTS:
        counts = [measure(source, a, op, b) for _, source in IMPLEMENTATIONS]
        manual, rv32m = counts
        ratio = manual / rv32m if rv32m else float("inf")
        print(f"| {label} | `{a} {op} {b}` | {manual} | {rv32m} | {ratio:.1f}x |")


if __name__ == "__main__":
    main()
