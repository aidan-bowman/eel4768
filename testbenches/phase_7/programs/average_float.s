# Single-precision average of ten values, accumulated left to right.
.data
input:  .word 0x3fc00000, 0xc0100000, 0x41a00000, 0x3e000000, 0x42c90000
        .word 0xc3b10000, 0x40700000, 0x44fa0000, 0xbf000000, 0x42280000
output: .word 0
zero:   .word 0x00000000
ten:    .word 0x41200000

.text
main:
    lui x5, 0x10010
    addi x6, x5, 0             # input pointer
    addi x7, x0, 0             # index
    addi x8, x5, 44            # floating zero constant
    addi x9, x5, 48            # floating ten constant
    flw f0, 0(x8)              # sum = 0.0
    addi x10, x0, 10
sum_loop:
    flw f1, 0(x6)
    fadd.s f0, f0, f1
    addi x6, x6, 4
    addi x7, x7, 1
    blt x7, x10, sum_loop
    flw f2, 0(x9)
    fdiv.s f3, f0, f2
    fsw f3, 40(x5)
    ebreak
