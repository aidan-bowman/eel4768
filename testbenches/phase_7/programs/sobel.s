# 3x3 Sobel filter over a 5x5 signed-intensity image.
# Each output is |Gx| + |Gy|, using RV32M multiplication.
.data
image: .word 10, 9, 9, 4, 0
       .word 0, 6, 6, 2, 2
       .word 5, 9, 8, 4, 3
       .word 7, 5, 5, 4, 3
       .word 8, 10, 8, 5, 0
gx:    .word -1, 0, 1, -2, 0, 2, -1, 0, 1
gy:    .word 1, 2, 1, 0, 0, 0, -1, -2, -1
out:   .word 0, 0, 0, 0, 0, 0, 0, 0, 0

.text
main:
    lui x5, 0x10010
    addi x6, x0, 0             # output row
row_loop:
    addi x7, x0, 0             # output column
col_loop:
    addi x9, x0, 0             # Gx accumulator
    addi x10, x0, 0            # Gy accumulator
    addi x11, x0, 0            # kernel row
kernel_row:
    addi x12, x0, 0            # kernel column
kernel_col:
    add x13, x6, x11           # image row = output row + kernel row
    slli x14, x13, 4
    slli x15, x13, 2
    add x14, x14, x15          # image row * 20 bytes
    add x15, x7, x12
    slli x15, x15, 2
    add x14, x14, x15
    add x14, x14, x5
    lw x16, 0(x14)             # image pixel

    slli x17, x11, 3
    slli x18, x11, 2
    add x17, x17, x18          # kernel row * 12 bytes
    slli x18, x12, 2
    add x17, x17, x18
    addi x18, x17, 100
    add x18, x18, x5
    lw x19, 0(x18)             # Gx coefficient
    mul x20, x16, x19
    add x9, x9, x20
    addi x18, x17, 136
    add x18, x18, x5
    lw x19, 0(x18)             # Gy coefficient
    mul x20, x16, x19
    add x10, x10, x20

    addi x12, x12, 1
    addi x18, x0, 3
    blt x12, x18, kernel_col
    addi x11, x11, 1
    addi x18, x0, 3
    blt x11, x18, kernel_row

    bge x9, x0, gx_nonnegative
    sub x9, x0, x9
gx_nonnegative:
    bge x10, x0, gy_nonnegative
    sub x10, x0, x10
gy_nonnegative:
    add x19, x9, x10
    slli x20, x6, 3
    slli x21, x6, 2
    add x20, x20, x21          # output row * 12 bytes
    slli x21, x7, 2
    add x20, x20, x21
    addi x20, x20, 172
    add x20, x20, x5
    sw x19, 0(x20)

    addi x7, x7, 1
    addi x20, x0, 3
    blt x7, x20, col_loop
    addi x6, x6, 1
    addi x20, x0, 3
    blt x6, x20, row_loop
    ebreak
