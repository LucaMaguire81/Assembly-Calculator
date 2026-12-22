# calc.s
# asm-calculator: a small command-line calculator in RISC-V RV32I (RARS).
#
# Milestone 4: multiplication by shift-and-add with signed overflow
# detection. Division lands in the next milestone.
#
# Input format: one token per line (first integer, operator, second integer).
# The "read integer" ecall reads a whole line and requires it to be a single
# integer, so they cannot share a line.
#
#     First integer: 7
#     Operator (+ - * /): -
#     Second integer: 3
#
# I/O uses RARS ecalls (print int, read int, print char, read char). The
# "no mul/div" rule applies to the mul/div *instructions* used to implement the
# arithmetic, not to the simulator's I/O services.

    # ---- RARS ecall numbers ----
    .eqv PRINT_INT    1
    .eqv PRINT_STRING 4
    .eqv READ_INT     5
    .eqv PRINT_CHAR   11
    .eqv READ_CHAR    12
    .eqv EXIT2        93    # terminate with the code in a0

    # ---- status / process exit codes ----
    .eqv EXIT_OK       0
    .eqv EXIT_OVERFLOW 1
    .eqv EXIT_DIV_ZERO 2
    .eqv EXIT_BAD_OP   3
    .eqv EXIT_INT_MIN  4

    .data
prompt_a:      .asciz "First integer: "
prompt_op:     .asciz "Operator (+ - * /): "
prompt_b:      .asciz "Second integer: "
space:         .asciz " "
newline:       .asciz "\n"
err_overflow:  .asciz "error: signed overflow\n"
err_bad_op:    .asciz "error: invalid operator\n"

    .text
    .globl main

# main: read a, op, b, dispatch on the operator, print the result.
# inputs:  none
# outputs: none (writes to stdout); on error prints a message and exits
# clobbers: s0 (a), s1 (op), s2 (b); callee-saved and saved below
main:
    addi sp, sp, -16
    sw   s0, 0(sp)
    sw   s1, 4(sp)
    sw   s2, 8(sp)

    la   a0, prompt_a
    li   a7, PRINT_STRING
    ecall
    jal  ra, read_int
    mv   s0, a0             # s0 = first integer

    la   a0, prompt_op
    li   a7, PRINT_STRING
    ecall
    jal  ra, read_op
    mv   s1, a0             # s1 = operator

    la   a0, prompt_b
    li   a7, PRINT_STRING
    ecall
    jal  ra, read_int
    mv   s2, a0             # s2 = second integer

    # dispatch on the operator character (read_op only lets in known operators)
    li   t0, '+'
    beq  s1, t0, main_add
    li   t0, '-'
    beq  s1, t0, main_sub
    li   t0, '*'
    beq  s1, t0, main_mul

main_add:
    mv   a0, s0
    mv   a1, s2
    jal  ra, add_checked
    j    main_check

main_sub:
    mv   a0, s0
    mv   a1, s2
    jal  ra, sub_checked
    j    main_check

main_mul:
    mv   a0, s0
    mv   a1, s2
    jal  ra, mul_checked

main_check:
    bnez a1, main_fail      # a1 != 0 means an error code
    jal  ra, print_int
    j    main_done

main_done:
    la   a0, newline
    li   a7, PRINT_STRING
    ecall
    lw   s0, 0(sp)
    lw   s1, 4(sp)
    lw   s2, 8(sp)
    addi sp, sp, 16
    li   a0, EXIT_OK
    li   a7, EXIT2
    ecall

main_fail:
    mv   a0, a1             # the status code doubles as the exit code
    j    print_error        # never returns

# read_int: read one signed 32-bit integer from stdin.
# inputs:  none
# outputs: a0 = value (RARS raises a runtime error on a non-integer line)
# clobbers: a7
read_int:
    li   a7, READ_INT
    ecall
    ret

# read_op: read one operator character and validate it.
# inputs:  none
# outputs: a0 = operator ('+', '-' or '*')
#          on any other character, prints an error and exits with EXIT_BAD_OP
# clobbers: a7, t0, t1
read_op:
    li   a7, READ_CHAR
    ecall
    mv   t0, a0             # t0 = character read

    li   t1, '+'
    beq  t0, t1, read_op_ok
    li   t1, '-'
    beq  t0, t1, read_op_ok
    li   t1, '*'
    beq  t0, t1, read_op_ok

    li   a0, EXIT_BAD_OP
    j    print_error        # never returns

read_op_ok:
    mv   a0, t0
    ret

# add_checked: signed addition a + b with overflow detection.
# inputs:  a0 = a, a1 = b
# outputs: a0 = a + b (two's complement wrap on overflow)
#          a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0, t1, t2
#
# Overflow rule: a and b must share a sign bit, and the wrapped result must
# disagree with that sign. XOR of two values has its sign bit set exactly when
# the operands differ in sign, so:
#   (a ^ b) < 0  -> operands differ, no overflow possible
#   (a ^ sum) < 0 -> result differs from a, so both must have been negative
#                    (or both positive), which is overflow.
add_checked:
    mv   t0, a0             # t0 = a
    add  a0, a0, a1         # a0 = a + b, wrapping
    xor  t1, t0, a1
    blt  t1, zero, add_checked_ok   # signs differ: cannot overflow
    xor  t2, t0, a0
    bge  t2, zero, add_checked_ok   # result agrees with a in sign: fine

    li   a1, EXIT_OVERFLOW
    ret

add_checked_ok:
    li   a1, EXIT_OK
    ret

# sub_checked: signed subtraction a - b with overflow detection.
# inputs:  a0 = a, a1 = b
# outputs: a0 = a - b (two's complement wrap on overflow)
#          a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0, t1, t2
#
# Overflow rule: a and b must differ in sign, and the wrapped result must
# differ from a in sign.
sub_checked:
    mv   t0, a0             # t0 = a
    sub  a0, a0, a1         # a0 = a - b, wrapping
    xor  t1, t0, a1
    bge  t1, zero, sub_checked_ok   # signs equal: cannot overflow
    xor  t2, t0, a0
    bge  t2, zero, sub_checked_ok   # result agrees with a in sign: fine

    li   a1, EXIT_OVERFLOW
    ret

sub_checked_ok:
    li   a1, EXIT_OK
    ret

# mul_checked: signed multiplication a * b, built from unsigned shift-and-add
# on the magnitudes (no mul instruction), followed by a sign fix-up.
# inputs:  a0 = a, a1 = b
# outputs: a0 = a * b, a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0-t6
#
# The magnitudes are multiplied into the 64-bit accumulator (t1:t0) one
# multiplier bit at a time, least significant first:
#   if the current multiplier bit is 1, add the current addend (t3:t2);
#   then shift the multiplier right and the addend left by one.
# A set bit in the high word means the true magnitude is at least 2^32 and
# cannot fit a signed 32-bit result.
mul_checked:
    mv   t2, a0             # t2:t3 = |a| as a 64-bit addend
    bge  t2, zero, mul_abs_a_done
    neg  t2, t2
mul_abs_a_done:
    li   t3, 0

    mv   t4, a1             # t4 = |b|, the multiplier
    bge  t4, zero, mul_abs_b_done
    neg  t4, t4
mul_abs_b_done:

    li   t0, 0              # accumulator low word
    li   t1, 0              # accumulator high word
    li   t5, 32             # one iteration per multiplier bit
mul_loop:
    andi t6, t4, 1
    beqz t6, mul_shift      # multiplier bit is 0: nothing to add
    add  t0, t0, t2         # low word += addend low
    sltu t6, t0, t2         # carry out of the low word (1 if it wrapped)
    add  t1, t1, t3         # high word += addend high
    add  t1, t1, t6         # plus the carry
mul_shift:
    srli t4, t4, 1          # multiplier >>= 1
    srli t6, t2, 31         # top bit of the addend low word...
    slli t3, t3, 1
    or   t3, t3, t6         # ...moves into the addend high word
    slli t2, t2, 1          # addend <<= 1 (64-bit)
    addi t5, t5, -1
    bnez t5, mul_loop

    bnez t1, mul_overflow   # high word set: magnitude is at least 2^32

    xor  t6, a0, a1         # product is negative iff the signs differ
    blt  t6, zero, mul_negative

    blt  t0, zero, mul_overflow     # positive result with bit 31 set: too big
    mv   a0, t0
    li   a1, EXIT_OK
    ret

mul_negative:
    bge  t0, zero, mul_negative_ok  # magnitude < 2^31: representable
    li   t6, 0x80000000             # only exactly 2^31 is representable
    bne  t0, t6, mul_overflow
mul_negative_ok:
    neg  a0, t0             # apply the sign (0x80000000 negates to itself)
    li   a1, EXIT_OK
    ret

mul_overflow:
    li   a1, EXIT_OVERFLOW
    ret

# print_int: print a0 as a signed decimal integer (delegates to ecall 1).
# inputs:  a0 = value
# outputs: none (writes to stdout)
# clobbers: a7
print_int:
    li   a7, PRINT_INT
    ecall
    ret

# print_error: print the message for an error code and terminate with it.
# inputs:  a0 = code (EXIT_OVERFLOW, EXIT_BAD_OP, ...)
# outputs: none (terminates the program, never returns)
# clobbers: a0, a7, t0, t1
print_error:
    mv   t1, a0             # keep the exit code

    li   t0, EXIT_OVERFLOW
    beq  t1, t0, print_error_overflow

    la   a0, err_bad_op     # default: anything else is a bad operator
    j    print_error_emit

print_error_overflow:
    la   a0, err_overflow

print_error_emit:
    li   a7, PRINT_STRING
    ecall
    mv   a0, t1
    li   a7, EXIT2
    ecall
