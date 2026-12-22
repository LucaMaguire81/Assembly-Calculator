# hello.s
# Milestone 1 smoke test: prove RARS runs headless on this machine.
#
# Purpose: print a fixed greeting, then exit cleanly.
# Inputs:  none.
# Outputs: none (writes to stdout via ecall).
# Clobbers: a0, a7.

    .eqv PRINT_STRING 4
    .eqv EXIT         10

    .data
msg:    .asciz "asm-calculator: RARS hello world\n"

    .text
    .globl main
main:
    la   a0, msg            # a0 = address of message
    li   a7, PRINT_STRING   # ecall 4: print string
    ecall

    li   a7, EXIT           # ecall 10: exit program
    ecall
