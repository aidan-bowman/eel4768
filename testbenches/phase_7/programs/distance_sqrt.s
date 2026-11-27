# Single-precision Euclidean distance using 32-bit IEEE-754 words.
# The two 3-4-5 examples both produce 5.0 (0x40a00000).
.data
points:   .word 0x00000000, 0x00000000, 0x40400000, 0x40800000
          .word 0xc0000000, 0x3f800000, 0x3f800000, 0x40a00000
distances: .word 0, 0

.text
main:
    lui x5, 0x10010
    flw f0, 0(x5)
    flw f1, 4(x5)
    flw f2, 8(x5)
    flw f3, 12(x5)
    fsub.s f4, f2, f0
    fsub.s f5, f3, f1
    fmul.s f4, f4, f4
    fmul.s f5, f5, f5
    fadd.s f4, f4, f5
    fsqrt.s f6, f4
    fsw f6, 32(x5)

    flw f0, 16(x5)
    flw f1, 20(x5)
    flw f2, 24(x5)
    flw f3, 28(x5)
    fsub.s f4, f2, f0
    fsub.s f5, f3, f1
    fmul.s f4, f4, f4
    fmul.s f5, f5, f5
    fadd.s f4, f4, f5
    fsqrt.s f6, f4
    fsw f6, 36(x5)
    ebreak
