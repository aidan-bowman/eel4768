# Multiply each of ten IEEE-754 single-precision values by 7.0.
.data
input:  .word 0x3fc00000, 0xc0100000, 0x41a00000, 0x3e000000, 0x42c90000
        .word 0xc3b10000, 0x40700000, 0x44fa0000, 0xbf000000, 0x42280000
output: .word 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
constant: .word 0x40e00000

.text
main:
    lui x5, 0x10010
    addi x6, x0, 0
    addi x7, x5, 0
    addi x8, x5, 40
    addi x9, x5, 80
    addi x10, x0, 10
loop:
    flw f0, 0(x7)
    flw f1, 0(x9)
    fmul.s f2, f0, f1
    fsw f2, 0(x8)
    addi x7, x7, 4
    addi x8, x8, 4
    addi x6, x6, 1
    blt x6, x10, loop
    ebreak
