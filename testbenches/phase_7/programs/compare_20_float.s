# Output 1 when a single-precision value is greater than 20.0; else output 0.
.data
input:  .word 0xc1f00000, 0x41700000, 0x41980000, 0x41a00000, 0x41a80000
        .word 0x42280000, 0x00000000, 0xbf800000, 0x42c80000, 0x41a00000
output: .word 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
constant: .word 0x41a00000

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
    flt.s x11, f1, f0
    sw x11, 0(x8)
    addi x7, x7, 4
    addi x8, x8, 4
    addi x6, x6, 1
    blt x6, x10, loop
    ebreak
