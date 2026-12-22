# asm-calculator

[![CI](https://github.com/LucaMaguire81/asm-calculator/actions/workflows/ci.yml/badge.svg)](https://github.com/LucaMaguire81/asm-calculator/actions/workflows/ci.yml)

A small command-line calculator written in RISC-V assembly (RV32I), run with the
RARS simulator. It reads two 32-bit signed integers and an operator (`+ - * /`),
computes the result and prints it, with proper error handling.

> Status: milestone 2 (input/echo and operator validation). Arithmetic lands in
> later milestones; the full README lands in milestone 8.

## Features (planned)

- Multiplication and division implemented manually (shift-and-add, shift-and-subtract).
- Signed overflow detection for `+`, `-`, `*`.
- Error handling: division by zero, invalid operator, `INT_MIN / -1`.
- Integer division truncated toward zero, printing quotient and remainder.
- A Python test runner with independent expected values, plus CI.

## Tech stack

- RISC-V RV32I assembly, RARS simulator (Java).
- Python 3 (standard library only) for the test runner.

## How to run

Requires a Java 17+ runtime. `nc` hides the copyright banner and `me` sends the
simulator messages to stderr, so stdout stays clean.

```sh
curl -L -o rars1_6.jar https://github.com/TheThirdOne/rars/releases/download/v1.6/rars1_6.jar
printf '7\n*\n3\n' | java -jar rars1_6.jar nc me src/calc.s
```

Input is one token per line: first integer, operator, second integer.

## How to test

```sh
python3 tests/run_tests.py
```

Set `JAVA` and `RARS` to override the `java` binary and the jar path.

## Project layout

```
src/     assembly source
tests/   Python test runner and case table
docs/    performance notes
```

## What I learned

TODO: write this myself.
