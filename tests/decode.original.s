# Task B. Only edit the lines inside the TODO markers.
.data
inst_word: .word 0x407302b3
name_add:     .asciz "add\n"
name_sub:     .asciz "sub\n"
name_and:     .asciz "and\n"
name_or:      .asciz "or\n"
name_addi:    .asciz "addi\n"
name_unknown: .asciz "unknown\n"

.text
.globl main
main:
    lw t0, inst_word
# BEGIN TODO
    # Classify the word in t0. Branch to the matching output label below.
# END TODO
out_unknown:
    la a0, name_unknown
    j show
out_add:
    la a0, name_add
    j show
out_sub:
    la a0, name_sub
    j show
out_and:
    la a0, name_and
    j show
out_or:
    la a0, name_or
    j show
out_addi:
    la a0, name_addi
show:
    li a7, 4
    ecall
    li a7, 10
    ecall
