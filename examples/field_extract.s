# Example 2. Extract each field, then print its value.
.data
.align 2
r_inst: .word 0x007302b3
i_inst: .word 0xfff30293
r_opcode_text: .asciz "R opcode="
i_opcode_text: .asciz "I opcode="
rd_text: .asciz " rd="
funct3_text: .asciz " funct3="
rs1_text: .asciz " rs1="
rs2_text: .asciz " rs2="
funct7_text: .asciz " funct7="
imm_text: .asciz " imm="

# Print a caption followed by the signed decimal value in a register.
.macro print_field (%caption, %value)
    la a0, %caption
    li a7, 4
    ecall
    mv a0, %value
    li a7, 1
    ecall
.end_macro

.macro newline
    li a0, 10
    li a7, 11
    ecall
.end_macro

.text
.globl main
main:
    lw t0, r_inst
    andi t1, t0, 0x7f
    print_field(r_opcode_text, t1)
    srli t1, t0, 7
    andi t1, t1, 0x1f
    print_field(rd_text, t1)
    srli t1, t0, 12
    andi t1, t1, 0x07
    print_field(funct3_text, t1)
    srli t1, t0, 15
    andi t1, t1, 0x1f
    print_field(rs1_text, t1)
    srli t1, t0, 20
    andi t1, t1, 0x1f
    print_field(rs2_text, t1)
    srli t1, t0, 25
    print_field(funct7_text, t1)
    newline

    lw t0, i_inst
    andi t1, t0, 0x7f
    print_field(i_opcode_text, t1)
    srli t1, t0, 7
    andi t1, t1, 0x1f
    print_field(rd_text, t1)
    srli t1, t0, 12
    andi t1, t1, 0x07
    print_field(funct3_text, t1)
    srli t1, t0, 15
    andi t1, t1, 0x1f
    print_field(rs1_text, t1)
    srai t1, t0, 20      # bit 31 supplies the sign.
    print_field(imm_text, t1)
    newline

    li a7, 10
    ecall
