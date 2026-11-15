# 環境確認用．入力，整数表示，同じ実行後のメモリ取得を検査する．編集不要．
.data
Cell: .word 0
.text
.globl main
main:
    # RV32: the logical shift of all ones by 31 leaves exactly one bit.
    li t1, -1
    srli t1, t1, 31
    li t2, 1
    bne t1, t2, wrong_width
    li a7, 5
    ecall
    addi a0, a0, 1
    la t0, Cell
    sw a0, 0(t0)
    li a7, 1
    ecall
    li a7, 10
    ecall
wrong_width:
    li a0, 32
    li a7, 93
    ecall
