# Signed integer average of ten values; RV32M division truncates toward zero.
.data
input:  .word -17, 5, -32, 44, -8, 100, 3, -29, 15, -104
output: .word 0

.text
main:
    lui x5, 0x10010
    addi x6, x5, 0             # input pointer
    addi x7, x0, 0             # index
    addi x8, x0, 0             # sum
    addi x9, x0, 10            # element count
sum_loop:
    lw x10, 0(x6)
    add x8, x8, x10
    addi x6, x6, 4
    addi x7, x7, 1
    blt x7, x9, sum_loop
    div x11, x8, x9
    sw x11, 40(x5)
    ebreak
