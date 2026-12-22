# calc_rv32m.s
# asm-calculator, RV32M variant: the same calculator but with the arithmetic
# done by the hardware mul/div instructions instead of the manual shift-and-add
# and restoring-division loops. Same input format, output format and error
# handling as src/calc.s; this file exists for the instruction-count comparison
# in docs/performance.md.
#
# Run it exactly like calc.s:
#     printf '1234567\n*\n987654\n' | java -jar rars1_6.jar nc me src/calc_rv32m.s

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
    .eqv INT_MIN 0x80000000     # -2^31, the most negative signed value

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

# read_int: read one signed 32-bit integer from stdin.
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

# add_checked: signed addition with overflow detection (same as calc.s).
# inputs:  a0 = a, a1 = b
# outputs: a0 = a + b (wrapped), a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0, t1, t2
add_checked:
    mv   t0, a0
    add  a0, a0, a1
    xor  t1, t0, a1
    blt  t1, zero, add_checked_ok   # signs differ: cannot overflow
    xor  t2, t0, a0
    bge  t2, zero, add_checked_ok   # sum has a's sign: fine
    li   a1, EXIT_OVERFLOW
    ret

add_checked_ok:
    li   a1, EXIT_OK
    ret

# sub_checked: signed subtraction with overflow detection (same as calc.s).
# inputs:  a0 = a, a1 = b
# outputs: a0 = a - b (wrapped), a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0, t1, t2
sub_checked:
    mv   t0, a0
    sub  a0, a0, a1
    xor  t1, t0, a1
    bge  t1, zero, sub_checked_ok   # signs equal: cannot overflow
    xor  t2, t0, a0
    bge  t2, zero, sub_checked_ok
    li   a1, EXIT_OVERFLOW
    ret

sub_checked_ok:
    li   a1, EXIT_OK
    ret

# mul_checked: signed multiplication with the RV32M instructions.
# inputs:  a0 = a, a1 = b
# outputs: a0 = a * b, a1 = EXIT_OK or EXIT_OVERFLOW
# clobbers: t0, t1
#
# mulh gives the top 32 bits of the signed 64-bit product, so the product fits
# in 32 bits iff that high word is exactly the sign extension of the low word.
mul_checked:
    mulh t0, a0, a1         # high word of a * b
    mul  a0, a0, a1         # low word of a * b
    srai t1, a0, 31         # sign extension of the low word
    bne  t0, t1, mul_overflow
    li   a1, EXIT_OK
    ret

mul_overflow:
    li   a1, EXIT_OVERFLOW
    ret

# div_trunc: signed division with the RV32M instructions, truncated toward
# zero (the ISA definition of div/rem, matching the manual routine).
# inputs:  a0 = dividend, a1 = divisor
# outputs: a0 = quotient, a2 = remainder (meaningful only when a1 == EXIT_OK)
#          a1 = EXIT_OK, EXIT_DIV_ZERO or EXIT_INT_MIN
# clobbers: t0
div_trunc:
    beqz a1, div_trunc_zero         # x / 0 is refused before the div runs
    li   t0, INT_MIN                # INT_MIN / -1 would wrap to INT_MIN
    bne  a0, t0, div_trunc_go
    li   t0, -1
    bne  a1, t0, div_trunc_go
    li   a1, EXIT_INT_MIN
    ret

div_trunc_zero:
    li   a1, EXIT_DIV_ZERO
    ret

div_trunc_go:
    div  t0, a0, a1         # quotient, truncated toward zero
    rem  a2, a0, a1         # remainder, sign follows the dividend
    mv   a0, t0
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
