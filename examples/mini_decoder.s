# Example 3. Read a word as data and print one name.
.data
inst_word: .word 0x407302b3
name_add:     .asciz "add\n"
name_sub:     .asciz "sub\n"
name_unknown: .asciz "unknown\n"

.text
.globl main
main:
    lw t0, inst_word
    la a0, name_unknown
    andi t1, t0, 0x7f
    li t2, 0x33
    bne t1, t2, show
    srli t1, t0, 12
    andi t1, t1, 7
    bne t1, zero, show
    srli t1, t0, 25
    beq t1, zero, is_add
    li t2, 0x20
    bne t1, t2, show
    la a0, name_sub
    j show
is_add:
    la a0, name_add
show:
    li a7, 4
    ecall
    li a7, 10
    ecall
