# calc.s
# asm-calculator: a small command-line calculator in RISC-V RV32I (RARS).
#
# Milestone 3: addition and subtraction with signed overflow detection.
# Multiplication and division land in later milestones.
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

    # dispatch on the operator character
    li   t0, '+'
    beq  s1, t0, main_add
    li   t0, '-'
    beq  s1, t0, main_sub

main_add:
    mv   a0, s0
    mv   a1, s2
    jal  ra, add_checked
    bnez a1, main_fail      # a1 != 0 means an error code
    jal  ra, print_int
    j    main_done

main_sub:
    mv   a0, s0
    mv   a1, s2
    jal  ra, sub_checked
    bnez a1, main_fail
    jal  ra, print_int
    # falls through to main_done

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
# outputs: a0 = operator ('+' or '-')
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
