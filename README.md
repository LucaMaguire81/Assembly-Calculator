# Assembly Calculator

[![CI](https://github.com/LucaMaguire81/Assembly-Calculator/actions/workflows/ci.yml/badge.svg)](https://github.com/LucaMaguire81/Assembly-Calculator/actions/workflows/ci.yml)

A command-line calculator in RISC-V assembly (RV32I), run with the RARS
simulator: reads two 32-bit signed integers and an operator, prints the result,
and reports errors (overflow, division by zero, bad operators) instead of
printing a wrapped value. Multiplication and division are implemented by hand
(shift-and-add, restoring subtraction), because the base RV32I instruction set
has no `mul` or `div` at all.

## Demo

```console
$ printf '7\n*\n3\n' | java -jar rars1_6.jar nc me src/calc.s 2>/dev/null
First integer: Operator (+ - * /): Second integer: 21

$ printf -- '-7\n/\n2\n' | java -jar rars1_6.jar nc me src/calc.s 2>/dev/null
First integer: Operator (+ - * /): Second integer: -3 -1

$ printf '2147483647\n+\n1\n' | java -jar rars1_6.jar nc me src/calc.s 2>/dev/null
First integer: Operator (+ - * /): Second integer: error: signed overflow

$ printf '1\n%%\n2\n' | java -jar rars1_6.jar nc me src/calc.s 2>/dev/null
First integer: Operator (+ - * /): error: invalid operator
```

`2>/dev/null` only hides RARS's own "Program terminated" notice; the program's
output goes to stdout, and errors also set the process exit code.

## Features

- `+ - * /` on 32-bit signed integers (two's complement).
- Multiplication by shift-and-add and division by restoring subtraction: only
  shifts, add/sub and branches, no `mul`/`div` instructions.
- Signed overflow detection for `+`, `-` and `*` from sign bits.
- Division truncates toward zero and prints `"<quotient> <remainder>"`; the
  remainder keeps the dividend's sign (the C/Java rule).
- Distinct exit codes per error, so scripts can tell them apart.
- 84-case test table with expected values computed independently in Python.
  The runner fails on a wrong result, a timeout, or a missing operator or exit
  code in the table.
- CI runs the table against both the manual version and an RV32M variant.
- Measured instruction counts for both variants in `docs/performance.md`.

## Tech stack

- RISC-V RV32I assembly, run with RARS 1.6 (Java 17+).
- Python 3 (standard library only) for the test runner and the measurement
  script.

## How to run

Requires a Java 17+ runtime.

```sh
curl -L -o rars1_6.jar https://github.com/TheThirdOne/rars/releases/download/v1.6/rars1_6.jar
printf '7\n*\n3\n' | java -jar rars1_6.jar nc me src/calc.s 2>/dev/null
# First integer: Operator (+ - * /): Second integer: 21
```

Input is one token per line: first integer, operator, second integer. `nc`
hides the RARS banner; `me` sends simulator notices to stderr, so stdout stays
clean for piping.

## How to test

```sh
python3 tests/run_tests.py                          # 84 cases; exits non-zero on failure
SOURCE=src/calc_rv32m.s python3 tests/run_tests.py  # same table, hardware mul/div
python3 tests/measure.py                            # instruction-count table
```

`JAVA` and `RARS` environment variables override the `java` binary and the jar
path.

## Project structure

```
src/calc.s              main program: manual arithmetic, RV32I only
src/calc_rv32m.s        same program with hardware mul/div (for comparison)
src/hello.s             milestone-1 smoke test
tests/run_tests.py      headless runner: exact stdout and exit-code checks
tests/cases.py          the case table, expected values computed in Python
tests/measure.py        instruction-count measurement for both variants
docs/design.md          algorithms, calling convention, exit codes
docs/performance.md     measured manual-vs-RV32M instruction counts
```

## Design decisions and trade-offs

- **Target RV32I without the M extension.** The point of the project is binary
  arithmetic at the level of shifts, adds and branches, and a base RV32I
  machine really has to work this way. `src/calc_rv32m.s` exists only to measure
  what the M extension would buy.
- **Division is truncation toward zero, not flooring**, and prints quotient and
  remainder on one line. That matches how C, Java and the RISC-V `div`/`rem`
  instructions behave, and makes the two implementations directly comparable.
  Examples: `7/2 = 3 r 1`, `-7/2 = -3 r -1`.
- **One token per line.** RARS's "read integer" ecall consumes a whole line and
  demands that it be a single integer, so `7 * 3` on one line is a simulator
  runtime error. Keeping one value per line makes that explicit instead of
  guessing.
- **Errors print a message and exit; they do not re-prompt.** The exit code is
  the error, which keeps the program scriptable and the tests exact. Invalid
  operators are rejected before the second integer is even read.
- **Exit codes:**

  | Code | Meaning |
  | --- | --- |
  | 0 | success |
  | 1 | signed overflow (`+`, `-`, `*`) |
  | 2 | division by zero |
  | 3 | invalid operator |
  | 4 | `INT_MIN / -1` |

  Termination uses RARS ecall 93 (`exit2`, the code in `a0`). Ecall 10 always
  exits 0 and would throw the code away.
- **I/O uses simulator ecalls**; the "no `mul`/`div`" rule is about the
  arithmetic instructions, not about printing.
- **Size.** `src/calc.s` is 261 lines of code and directives, 360 total with
  the per-routine header comments (purpose, inputs, outputs, registers
  clobbered) that the brief requires, and the long algorithm explanations live
  in `docs/design.md` instead.

## Calling convention

RISC-V standard: arguments in `a0-a7`, result in `a0`, error status in `a1`
(`0` means OK), `ra` for the return address, `t0-t6` caller-saved, `s0-s11`
callee-saved and saved by whoever uses them. `div_trunc` returns the remainder
in `a2`. The full per-routine table is in `docs/design.md`.

## Performance

Executed-instruction counts, measured with RARS's `ic` flag (`python3
tests/measure.py`, identical across three runs):

| Operation | Input | Manual | RV32M | Manual / RV32M |
| --- | --- | ---: | ---: | ---: |
| addition | `1234567 + 7654321` | 67 | 67 | 1.0x |
| subtraction | `1234567 - 7654321` | 69 | 69 | 1.0x |
| multiplication (sparse multiplier) | `12345 * 6789` | 394 | 73 | 5.4x |
| multiplication (dense multiplier) | `2 * 1073741823` | 490 | 73 | 6.7x |
| division | `1234567890 / 98765` | 366 | 89 | 4.1x |
| division | `2147483647 / 1` | 416 | 89 | 4.7x |

Almost all of the addition row is I/O scaffolding; the manual multiply and
divide cost roughly 300 to 400 extra instructions per operation, and the
multiply cost scales with the number of set bits in the multiplier (exactly
4 instructions per set bit). Instruction counts are not cycles, and base RV32I
has no `mul`/`div` at all, so this is "what the M extension would buy", not a
speed measurement. Details in `docs/performance.md`.

## Possible future work

- An interactive `y/n` loop after each result.
- A `--base` option to print results in hex or binary.

Both were left out to keep the program near the 300-line budget.
