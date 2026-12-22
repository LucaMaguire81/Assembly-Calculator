# asm-calculator

A small command-line calculator written in RISC-V assembly (RV32I), run with the
RARS simulator. It reads two 32-bit signed integers and an operator (`+ - * /`),
computes the result and prints it, with proper error handling.

> Status: scaffold (milestone 1). Full README lands in milestone 8.

## Features (planned)

- Multiplication and division implemented manually (shift-and-add, shift-and-subtract).
- Signed overflow detection for `+`, `-`, `*`.
- Error handling: division by zero, invalid operator, `INT_MIN / -1`.
- Integer division truncated toward zero, printing quotient and remainder.
- A Python test runner with independent expected values, plus CI.

## Tech stack

- RISC-V RV32I assembly, RARS simulator (Java).
- Python 3 (standard library only) for the test runner.

## How to run (planned)

```sh
# once a JDK and RARS are available
java -jar rars.jar nc a0 src/calc.s
```

## Project layout

```
src/     assembly source
tests/   Python test runner and case table
docs/    performance notes
```

## What I learned

TODO: write this myself.
