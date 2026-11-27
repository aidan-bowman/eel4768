# Output 1 when a signed integer is greater than 20; otherwise output 0.
.data
input:  .word -30, 15, 19, 20, 21, 42, 0, -1, 100, 20
output: .word 0, 0, 0, 0, 0, 0, 0, 0, 0, 0

.text
main:
    lui x5, 0x10010
    addi x6, x0, 0
    addi x7, x5, 0
    addi x8, x5, 40
    addi x9, x0, 20
    addi x10, x0, 10
loop:
    lw x11, 0(x7)
    slt x12, x9, x11
    sw x12, 0(x8)
    addi x7, x7, 4
    addi x8, x8, 4
    addi x6, x6, 1
    blt x6, x10, loop
    ebreak
