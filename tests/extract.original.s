# Task A. Only edit the lines inside the TODO markers.
.data
.align 2
r_inst: .word 0x007302b3
i_inst: .word 0xfff30293
r_fields: .space 24
i_fields: .space 20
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
    lw t1, i_inst
# BEGIN TODO
    # Store six R fields in r_fields and five I fields in i_fields.
    # The offsets and output order are listed in README.
# END TODO
    la t2, r_fields
    lw t3, 0(t2)
    print_field(r_opcode_text, t3)
    lw t3, 4(t2)
    print_field(rd_text, t3)
    lw t3, 8(t2)
    print_field(funct3_text, t3)
    lw t3, 12(t2)
    print_field(rs1_text, t3)
    lw t3, 16(t2)
    print_field(rs2_text, t3)
    lw t3, 20(t2)
    print_field(funct7_text, t3)
    newline

    la t2, i_fields
    lw t3, 0(t2)
    print_field(i_opcode_text, t3)
    lw t3, 4(t2)
    print_field(rd_text, t3)
    lw t3, 8(t2)
    print_field(funct3_text, t3)
    lw t3, 12(t2)
    print_field(rs1_text, t3)
    lw t3, 16(t2)
    print_field(imm_text, t3)
    newline

    li a7, 10
    ecall
