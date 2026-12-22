# calc.s
# asm-calculator: a command-line calculator in RISC-V RV32I (RARS).
#
# Milestone 5: +, -, * and / on 32-bit signed integers. Multiplication and
# division use only shifts, add/sub and branches; the mul/div instructions are
# never used here (src/calc_rv32m.s is the variant that does).
#
# Input: one token per line (first integer, operator, second integer).
# Output: the result on its own line. Division prints "<quotient> <remainder>"
# truncated toward zero with the remainder taking the dividend's sign.
# Errors print a message and exit with a distinct code:
# 1 overflow, 2 division by zero, 3 invalid operator, 4 INT_MIN / -1.
#
# I/O uses RARS ecalls. Algorithm notes and the calling convention are in
# docs/design.md.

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

    # ---- numeric constants ----
    .eqv WORD_BITS  32          # bits per register: loop count for the
                                # manual multiply and divide
    .eqv SIGN_SHIFT 31          # shift that moves the sign bit to position 0
    .eqv INT_MIN    0x80000000  # -2^31, the most negative signed value

    .data
prompt_a:     .asciz "First integer: "
prompt_op:    .asciz "Operator (+ - * /): "
prompt_b:     .asciz "Second integer: "
space:        .asciz " "
newline:      .asciz "\n"
err_overflow: .asciz "error: signed overflow\n"
err_bad_op:   .asciz "error: invalid operator\n"
err_div_zero: .asciz "error: division by zero\n"
err_int_min:  .asciz "error: INT_MIN divided by -1 overflows\n"

    .text
    .globl main

# main: read a, op, b, dispatch on the operator, print the result.
# inputs:  none
# outputs: none (writes to stdout; exits non-zero on error)
# clobbers: s0 (a), s1 (op), s2 (b), s3 (division remainder); saved below
main:
    addi sp, sp, -16
    sw   s0, 0(sp)
    sw   s1, 4(sp)
    sw   s2, 8(sp)
    sw   s3, 12(sp)

    la   a0, prompt_a
    li   a7, PRINT_STRING
    ecall
    jal  ra, read_int
    mv   s0, a0

    la   a0, prompt_op
    li   a7, PRINT_STRING
    ecall
    jal  ra, read_op
    mv   s1, a0

    la   a0, prompt_b
    li   a7, PRINT_STRING
    ecall
    jal  ra, read_int
    mv   s2, a0

    # dispatch on the operator (read_op only admits the four known ones)
    mv   a0, s0
    mv   a1, s2
    li   t0, '+'
    beq  s1, t0, main_add
    li   t0, '-'
    beq  s1, t0, main_sub
    li   t0, '*'
    beq  s1, t0, main_mul
    li   t0, '/'
    beq  s1, t0, main_div

main_add:
    jal  ra, add_checked
    j    main_check

main_sub:
    jal  ra, sub_checked
    j    main_check

main_mul:
    jal  ra, mul_checked
    j    main_check

main_div:
    jal  ra, div_trunc
    bnez a1, main_fail
    mv   s3, a2             # keep the remainder while printing the quotient
    jal  ra, print_int
    la   a0, space
    li   a7, PRINT_STRING
    ecall
    mv   a0, s3
    jal  ra, print_int      # then the remainder
    j    main_done

main_check:
    bnez a1, main_fail      # a1 != 0 is an error code
    jal  ra, print_int
    j    main_done

main_done:
    la   a0, newline
    li   a7, PRINT_STRING
    ecall
    lw   s0, 0(sp)
    lw   s1, 4(sp)
    lw   s2, 8(sp)
    lw   s3, 12(sp)
    addi sp, sp, 16
    li   a0, EXIT_OK
    li   a7, EXIT2
    ecall

main_fail:
    mv   a0, a1             # the status code doubles as the exit code
    j    print_error        # never returns

# read_int: read one signed 32-bit integer from stdin (RARS itself errors on a
# non-integer line, which the test runner turns into a non-zero exit).
# inputs:  none
# outputs: a0 = value
# clobbers: a7
read_int:
    li   a7, READ_INT
    ecall
    ret

# read_op: read one operator character and validate it.
# inputs:  none
# outputs: a0 = operator ('+', '-', '*' or '/')
# clobbers: a7, t0, t1
read_op:
    li   a7, READ_CHAR
    ecall
    mv   t0, a0

    li   t1, '+'
    beq  t0, t1, read_op_ok
    li   t1, '-'
    beq  t0, t1, read_op_ok
    li   t1, '*'
    beq  t0, t1, read_op_ok
    li   t1, '/'
    beq  t0, t1, read_op_ok

    li   a0, EXIT_BAD_OP    # unknown operator: report and terminate
    j    print_error        # never returns

read_op_ok:
    mv   a0, t0
    ret

# add_checked: signed addition with overflow detection.
# inputs:  a0 = a, a1 = b
# outputs: a0 = a + b (two's complement wrap), a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0, t1, t2
#
# (a ^ b) has its sign bit set iff the operands differ in sign, which rules
# overflow out. Otherwise overflow is exactly when a and the sum differ in
# sign (see the truth table in docs/design.md).
add_checked:
    mv   t0, a0             # t0 = a
    add  a0, a0, a1         # a0 = a + b, wrapping
    xor  t1, t0, a1
    blt  t1, zero, add_checked_ok   # signs differ: cannot overflow
    xor  t2, t0, a0
    bge  t2, zero, add_checked_ok   # sum has a's sign: fine
    li   a1, EXIT_OVERFLOW
    ret

add_checked_ok:
    li   a1, EXIT_OK
    ret

# sub_checked: signed subtraction with overflow detection.
# inputs:  a0 = a, a1 = b
# outputs: a0 = a - b (two's complement wrap), a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0, t1, t2
#
# Overflow requires operands of different signs and a result whose sign
# differs from a's (same xor trick as add_checked).
sub_checked:
    mv   t0, a0             # t0 = a
    sub  a0, a0, a1         # a0 = a - b, wrapping
    xor  t1, t0, a1
    bge  t1, zero, sub_checked_ok   # signs equal: cannot overflow
    xor  t2, t0, a0
    bge  t2, zero, sub_checked_ok
    li   a1, EXIT_OVERFLOW
    ret

sub_checked_ok:
    li   a1, EXIT_OK
    ret

# mul_checked: signed multiplication by unsigned shift-and-add on the
# magnitudes followed by a sign fix-up. No mul instruction.
# inputs:  a0 = a, a1 = b
# outputs: a0 = a * b, a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0-t6
# Algorithm and overflow rule: docs/design.md.
mul_checked:
    mv   t2, a0             # t2:t3 = |a|, the 64-bit addend
    bge  t2, zero, mul_abs_a
    neg  t2, t2
mul_abs_a:
    li   t3, 0
    mv   t4, a1             # t4 = |b|, the multiplier
    bge  t4, zero, mul_abs_b
    neg  t4, t4
mul_abs_b:
    li   t0, 0              # accumulator low word
    li   t1, 0              # accumulator high word
    li   t5, WORD_BITS
mul_loop:
    andi t6, t4, 1
    beqz t6, mul_shift      # multiplier bit is 0: nothing to add
    add  t0, t0, t2
    sltu t6, t0, t2         # carry out of the low word
    add  t1, t1, t3
    add  t1, t1, t6
mul_shift:
    srli t4, t4, 1          # multiplier >>= 1
    srli t6, t2, SIGN_SHIFT # move the addend's top bit...
    slli t3, t3, 1
    or   t3, t3, t6         # ...into the addend high word
    slli t2, t2, 1          # addend <<= 1 (64-bit)
    addi t5, t5, -1
    bnez t5, mul_loop
    bnez t1, mul_overflow   # high word set: magnitude is at least 2^32
    xor  t6, a0, a1         # product is negative iff the signs differ
    blt  t6, zero, mul_negative
    blt  t0, zero, mul_overflow     # positive and bit 31 set: too large
    mv   a0, t0
    li   a1, EXIT_OK
    ret
mul_negative:
    bge  t0, zero, mul_negative_ok  # magnitude < 2^31: representable
    li   t6, INT_MIN                # only exactly 2^31 is representable
    bne  t0, t6, mul_overflow
mul_negative_ok:
    neg  a0, t0             # apply the sign (INT_MIN negates to itself)
    li   a1, EXIT_OK
    ret
mul_overflow:
    li   a1, EXIT_OVERFLOW
    ret

# div_trunc: signed division truncated toward zero by restoring division on
# the magnitudes. No div instruction.
# inputs:  a0 = dividend, a1 = divisor
# outputs: a0 = quotient, a2 = remainder (meaningful only when a1 == EXIT_OK)
#          a1 = EXIT_OK, EXIT_DIV_ZERO or EXIT_INT_MIN
# clobbers: t0-t6
# Algorithm, rounding and the two error cases: docs/design.md.
div_trunc:
    beqz a1, div_trunc_zero         # x / 0 has no result
    li   t0, INT_MIN                # INT_MIN / -1 is the only overflow case
    bne  a0, t0, div_trunc_go
    li   t1, -1
    bne  a1, t1, div_trunc_go
    li   a1, EXIT_INT_MIN
    ret
div_trunc_zero:
    li   a1, EXIT_DIV_ZERO
    ret
div_trunc_go:
    mv   t0, a0             # t0 = |dividend|
    xor  t4, a0, a1         # quotient is negative iff the signs differ
    bge  t0, zero, div_abs_a
    neg  t0, t0
div_abs_a:
    mv   t1, a1             # t1 = |divisor|
    bge  t1, zero, div_abs_b
    neg  t1, t1
div_abs_b:
    li   t2, 0              # quotient magnitude
    li   t3, 0              # remainder
    li   t5, WORD_BITS
div_loop:
    slli t3, t3, 1
    srli t6, t0, SIGN_SHIFT # next dividend bit, most significant first
    or   t3, t3, t6
    slli t0, t0, 1
    slli t2, t2, 1
    bltu t3, t1, div_next   # remainder < divisor: quotient bit stays 0
    sub  t3, t3, t1
    ori  t2, t2, 1          # quotient bit = 1
div_next:
    addi t5, t5, -1
    bnez t5, div_loop
    bge  t4, zero, div_q_pos
    neg  t2, t2             # apply the quotient sign
div_q_pos:
    bge  a0, zero, div_r_pos
    neg  t3, t3             # the remainder keeps the dividend's sign
div_r_pos:
    mv   a0, t2
    mv   a2, t3
    li   a1, EXIT_OK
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
# inputs:  a0 = error code
# outputs: none (never returns)
# clobbers: a0, a7, t0, t1
print_error:
    mv   t1, a0             # keep the exit code
    li   t0, EXIT_OVERFLOW
    beq  t1, t0, print_error_overflow
    li   t0, EXIT_DIV_ZERO
    beq  t1, t0, print_error_div_zero
    li   t0, EXIT_INT_MIN
    beq  t1, t0, print_error_int_min
    la   a0, err_bad_op     # anything else is a bad operator
    j    print_error_emit
print_error_overflow:
    la   a0, err_overflow
    j    print_error_emit
print_error_div_zero:
    la   a0, err_div_zero
    j    print_error_emit
print_error_int_min:
    la   a0, err_int_min
print_error_emit:
    li   a7, PRINT_STRING
    ecall
    mv   a0, t1
    li   a7, EXIT2
    ecall
