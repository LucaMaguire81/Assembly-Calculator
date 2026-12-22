# calc.s
# asm-calculator: a small command-line calculator in RISC-V RV32I (RARS).
#
# Milestone 2: read two integers and an operator, echo them back, and reject
# an invalid operator. Arithmetic lands in later milestones.
#
# Input format: one token per line, that is the first integer, then the
# operator, then the second integer. The "read integer" ecall reads a whole
# line and requires it to be a single integer, so the tabs below are input,
# not decoration.
#
#     First integer: 7
#     Operator (+ - * /): *
#     Second integer: 3
#
# I/O is done with RARS ecalls (print int, read int, print char, read char).
# The "no mul/div" rule applies to the mul/div *instructions* used for the
# arithmetic, not to the simulator's I/O services.

    # ---- RARS ecall numbers ----
    .eqv PRINT_INT    1
    .eqv PRINT_STRING 4
    .eqv READ_INT     5
    .eqv PRINT_CHAR   11
    .eqv READ_CHAR    12
    .eqv EXIT2        93    # exit with the code in a0

    # ---- process exit codes ----
    .eqv EXIT_OK       0
    .eqv EXIT_OVERFLOW 1
    .eqv EXIT_DIV_ZERO 2
    .eqv EXIT_BAD_OP   3
    .eqv EXIT_INT_MIN  4

    .data
prompt_a:    .asciz "First integer: "
prompt_op:   .asciz "Operator (+ - * /): "
prompt_b:    .asciz "Second integer: "
echo_label:  .asciz "You entered: "
space:       .asciz " "
newline:     .asciz "\n"
err_bad_op:  .asciz "error: invalid operator\n"

    .text
    .globl main

# main: read a, op, b and echo the parsed expression.
# inputs:  none
# outputs: none (writes to stdout); exits with EXIT_BAD_OP on a bad operator
# clobbers: s0 (a), s1 (op), s2 (b); callee-saved, saved below
main:
    addi sp, sp, -16        # save s0-s2 that this routine uses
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

    # echo the parsed expression back to the user
    la   a0, echo_label
    li   a7, PRINT_STRING
    ecall
    mv   a0, s0
    jal  ra, print_int
    la   a0, space
    li   a7, PRINT_STRING
    ecall
    mv   a0, s1
    li   a7, PRINT_CHAR
    ecall
    la   a0, space
    li   a7, PRINT_STRING
    ecall
    mv   a0, s2
    jal  ra, print_int
    la   a0, newline
    li   a7, PRINT_STRING
    ecall

    lw   s0, 0(sp)          # restore s0-s2
    lw   s1, 4(sp)
    lw   s2, 8(sp)
    addi sp, sp, 16
    li   a0, EXIT_OK
    li   a7, EXIT2
    ecall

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
# outputs: a0 = operator ('+', '-', '*', '/')
#          on an invalid operator, prints an error and exits with EXIT_BAD_OP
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
    li   t1, '/'
    beq  t0, t1, read_op_ok

    la   a0, err_bad_op     # anything else is invalid: report and exit
    li   a7, PRINT_STRING
    ecall
    li   a0, EXIT_BAD_OP
    li   a7, EXIT2
    ecall

read_op_ok:
    mv   a0, t0
    ret

# print_int: print a0 as a signed decimal integer (delegates to ecall 1).
# inputs:  a0 = value
# outputs: none (writes to stdout)
# clobbers: a7
print_int:
    li   a7, PRINT_INT
    ecall
    ret
