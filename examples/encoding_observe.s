# Source • Basic • Code. Assemble this file on its own.
.data
.align 2
buffer: .word 0, 0, 42

.text
.globl main
main:
    la t1, buffer       # The base remains valid for lw and sw below.
    li t2, 3
    add t0, t1, t2      # observe
    addi t0, t1, -1     # observe
    addi t0, t1, 10     # observe
    lw t0, 8(t1)        # observe
    sw t0, 8(t1)        # observe
    li a7, 10
    ecall
