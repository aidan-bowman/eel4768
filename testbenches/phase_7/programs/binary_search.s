# Binary search in a sorted signed 32-bit array; test found and absent keys.
# Results are array indices, or -1 for an absent key.
.data
values:  .word -20, -3, 0, 4, 9, 15, 23, 31, 42, 99
needles: .word 23, 100
results: .word 0, 0

.text
main:
    lui x5, 0x10010
    addi x6, x0, 0             # query index
    addi x7, x0, 2             # query count
    addi x8, x5, 40            # needles
    addi x9, x5, 48            # result array
query_loop:
    lw x10, 0(x8)              # needle
    addi x11, x0, 0             # left
    addi x12, x0, 9             # right
search_loop:
    blt x12, x11, not_found
    add x13, x11, x12
    srai x13, x13, 1            # mid = (left + right) / 2
    slli x14, x13, 2
    add x14, x5, x14
    lw x15, 0(x14)              # values[mid]
    blt x10, x15, search_left
    blt x15, x10, search_right
    jal x0, save_result
search_left:
    addi x12, x13, -1
    jal x0, search_loop
search_right:
    addi x11, x13, 1
    jal x0, search_loop
not_found:
    addi x13, x0, -1
save_result:
    sw x13, 0(x9)
    addi x8, x8, 4
    addi x9, x9, 4
    addi x6, x6, 1
    blt x6, x7, query_loop
    ebreak
