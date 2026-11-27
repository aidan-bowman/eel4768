# 3x3 integer matrix multiplication: C = A * B.
# Uses RV32M mul; result matrix begins at dmem word 18 (byte offset 72).
.data
a: .word 1, 2, 3, 4, 5, 6, 7, 8, 9
b: .word 9, 8, 7, 6, 5, 4, 3, 2, 1
c: .word 0, 0, 0, 0, 0, 0, 0, 0, 0

.text
main:
    lui x5, 0x10010
    addi x6, x0, 0             # row
row_loop:
    addi x7, x0, 0             # column
col_loop:
    addi x8, x0, 0             # k
    addi x9, x0, 0             # sum
    slli x10, x6, 3
    slli x12, x6, 2
    add x10, x10, x12
    add x10, x5, x10           # A row pointer
    slli x11, x7, 2
    addi x11, x11, 36
    add x11, x5, x11           # B column pointer
inner_loop:
    slli x12, x8, 2
    add x13, x10, x12
    lw x13, 0(x13)
    slli x14, x8, 3
    slli x15, x8, 2
    add x14, x14, x15          # k * 12
    add x14, x11, x14
    lw x14, 0(x14)
    mul x15, x13, x14
    add x9, x9, x15
    addi x8, x8, 1
    addi x12, x0, 3
    blt x8, x12, inner_loop
    slli x12, x6, 3
    slli x13, x6, 2
    add x12, x12, x13
    slli x13, x7, 2
    add x12, x12, x13
    addi x12, x12, 72
    add x12, x5, x12
    sw x9, 0(x12)
    addi x7, x7, 1
    addi x12, x0, 3
    blt x7, x12, col_loop
    addi x6, x6, 1
    addi x12, x0, 3
    blt x6, x12, row_loop
    ebreak
