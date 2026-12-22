# Performance: manual arithmetic vs RV32M

How many instructions does each implementation actually execute? This is the
course module on performance, so the numbers below were measured, not guessed.

## Method

- RARS 1.6, `ic` flag ("display count of basic instructions executed"). RARS
  prints the count on stderr after the program ends.
- Both files run the same program structure: identical prompts, parsing,
  dispatch, printing and error handling. Only the arithmetic routines differ.
  Any difference in the totals is therefore the arithmetic itself.
- Reproduce with:

  ```sh
  python3 tests/measure.py
  ```

- Environment: macOS 26.7.1 (Intel x86_64), Temurin 17.0.21.1, RARS 1.6.
- The counts were identical across three consecutive runs.

## Measurements

| Operation | Input | Manual | RV32M | Manual / RV32M |
| --- | --- | ---: | ---: | ---: |
| addition | `1234567 + 7654321` | 67 | 67 | 1.0x |
| subtraction | `1234567 - 7654321` | 69 | 69 | 1.0x |
| multiplication (sparse multiplier) | `12345 * 6789` | 394 | 73 | 5.4x |
| multiplication (dense multiplier) | `2 * 1073741823` | 490 | 73 | 6.7x |
| division | `1234567890 / 98765` | 366 | 89 | 4.1x |
| division (quotient 2147483647) | `2147483647 / 1` | 416 | 89 | 4.7x |

## What the numbers say

- **Addition and subtraction are identical.** They never needed mul/div, so the
  two variants share the same code and execute the same 67 and 69 instructions.
  Almost all of that is the prompt/read/print/exit scaffolding; the checked
  arithmetic itself is 8 instructions.
- **Multiplication cost scales with the multiplier's bits.** The manual version
  always runs 32 loop iterations and adds the addend once per set bit: `6789`
  (6 bits set) costs 394, `1073741823` (30 bits set) costs 490, a 321 to 417
  instruction premium over the hardware version, which is a constant 73. The
  96-instruction gap between the two rows is exactly 24 extra set bits times
  4 instructions per addition (add, carry check, high add, carry add).
- **Division cost is roughly constant, with a twist.** The manual version always
  runs exactly 32 restoring steps, but iterations where the remainder is below
  the divisor skip the subtract. Dividing by 1 almost never skips, which is why
  `2147483647 / 1` (416) is the most expensive case measured and
  `1234567890 / 98765` (366) is cheaper. The hardware version is a constant 89.
- Subtracting the shared scaffolding, the manual `*` and `/` execute roughly
  300 to 400 more instructions than the hardware versions for these inputs.

## Caveats

- Instructions are not cycles. On real RV32M hardware, `mul`/`div` can take
  several cycles each, so the ratio is an upper bound on the speed difference,
  not a time measurement. RARS counts instructions, not clock cycles.
- RV32M is an optional extension. A base RV32I machine (what `src/calc.s`
  targets) has no `mul`/`div` at all, so for it the manual versions are not a
  slower alternative, they are the only option. The comparison answers "what
  would the M extension buy us", which is exactly the trade-off the course
  module is about.
