# Design notes

Why the calculator is built this way, aimed at someone reading the code for
the first time. The short version of everything that would otherwise bloat
`src/calc.s` with comments.

## Calling convention

RISC-V standard conventions:

- Arguments in `a0-a7`; primary result in `a0`; error status in `a1`
  (`EXIT_OK` = 0 when there is no error); `div_trunc` additionally returns the
  remainder in `a2`.
- Return address in `ra`. `s0-s11` are callee-saved; any routine that uses one
  saves and restores it. `t0-t6` and `a0-a7` are caller-saved.

| Routine | Inputs | Outputs | Clobbers |
| --- | --- | --- | --- |
| `main` | none | none (writes stdout) | `s0-s3` (saved) |
| `read_int` | none | `a0` = value | `a7` |
| `read_op` | none | `a0` = operator char | `a7`, `t0`, `t1` |
| `add_checked` | `a0`, `a1` | `a0` = sum, `a1` = status | `t0-t2` |
| `sub_checked` | `a0`, `a1` | `a0` = difference, `a1` = status | `t0-t2` |
| `mul_checked` | `a0`, `a1` | `a0` = product, `a1` = status | `t0-t6` |
| `div_trunc` | `a0` = dividend, `a1` = divisor | `a0` = quotient, `a2` = remainder, `a1` = status | `t0-t6` |
| `print_int` | `a0` = value | none | `a7` |
| `print_error` | `a0` = error code | none (terminates) | `a0`, `a7`, `t0`, `t1` |

## Exit codes

Errors are reported on stdout and the process exits with a code that names the
error, so scripts can tell them apart:

| Code | Meaning |
| --- | --- |
| 0 | success |
| 1 | signed overflow (`+`, `-`, `*`) |
| 2 | division by zero |
| 3 | invalid operator |
| 4 | `INT_MIN / -1` |

The termination uses RARS ecall 93 (`exit2`, code in `a0`). Ecall 10 always
exits 0 and would throw the code away.

## Input

RARS ecall 5 (`read int`) consumes a whole line and requires it to parse as one
integer. That is why the calculator reads one token per line; feeding `7 * 3`
on a single line is a runtime error from the simulator, not from our code.

## Multiplication without `mul`

`a * b` on the magnitudes, 32 iterations, least significant multiplier bit
first:

1. If the current multiplier bit is 1, add the 64-bit addend `|a| << i` to the
   64-bit accumulator `(high:low)`.
2. Shift the multiplier right and the addend left.

The 64-bit accumulator catches everything the 32-bit view would drop: any set
bit in `high` means the magnitude is at least 2^32, far outside signed 32-bit
range. With `high == 0`:

- positive result: representable iff bit 31 of `low` is 0;
- negative result: representable iff the magnitude is at most 2^31, and the
  only magnitude equal to 2^31 that fits is `INT_MIN` itself.

The sign is fixed up at the end: the product is negative exactly when the two
operands differ in sign.

## Division without `div`

Restoring division on the magnitudes, 32 iterations, most significant dividend
bit first:

1. `remainder = (remainder << 1) | next dividend bit`.
2. If `remainder >= divisor`, `remainder -= divisor` and the current quotient
   bit is 1.

Rounding matches C and Java: truncation toward zero, the remainder takes the
dividend's sign:

| Expression | Quotient | Remainder |
| --- | --- | --- |
| `7 / 2` | `3` | `1` |
| `-7 / 2` | `-3` | `-1` |
| `7 / -2` | `-3` | `1` |
| `-7 / -2` | `3` | `-1` |

Two cases are refused before dividing, because the result is not representable
in 32 bits or is undefined:

- divisor 0: exit 2;
- `INT_MIN / -1`: exit 4.

The quotient is negated at the end when the operands' signs differ; the
remainder is negated when the dividend was negative.

## Why not just use `mul` and `div`

The point of the project is to show how binary arithmetic works at the level
of shifts, adds and branches. The RV32I base set has no multiply or divide
instructions at all, so the manual versions are what a real RV32I machine would
have to do. `src/calc_rv32m.s` keeps the same interface but uses the hardware
instructions, and `docs/performance.md` compares the executed instruction
counts.
