# Multiply each of ten signed 32-bit integers by 7 using RV32M.
.data
input:  .word -8, 0, 3, 11, -17, 29, 101, -100, 256, -3
output: .word 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

.text
main:
    lui x5, 0x10010
    addi x6, x0, 0
    addi x7, x5, 0
    addi x8, x5, 40
    addi x9, x0, 7
    addi x10, x0, 10
loop:
    lw x11, 0(x7)
    mul x11, x11, x9
    sw x11, 0(x8)
    addi x7, x7, 4
    addi x8, x8, 4
    addi x6, x6, 1
    blt x6, x10, loop
    ebreak
