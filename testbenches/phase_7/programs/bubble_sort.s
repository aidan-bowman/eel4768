# Ascending in-place bubble sort of signed 32-bit integers.
.data
values: .word 23, -4, 7, 0, 19, -11, 7, 3

.text
main:
    lui x5, 0x10010
    addi x6, x0, 8             # element count
pass_start:
    addi x7, x0, 0             # swapped = false
    addi x8, x0, 0             # i = 0
    addi x9, x5, 0             # pointer to values[i]
pair_loop:
    addi x10, x6, -1
    bge x8, x10, pass_done
    lw x11, 0(x9)
    lw x12, 4(x9)
    bge x12, x11, no_swap      # signed comparison: left <= right
    sw x12, 0(x9)
    sw x11, 4(x9)
    addi x7, x0, 1
no_swap:
    addi x8, x8, 1
    addi x9, x9, 4
    jal x0, pair_loop
pass_done:
    bne x7, x0, pass_start
    ebreak
