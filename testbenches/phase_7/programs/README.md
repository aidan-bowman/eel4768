# Phase 7 programs

Run each program from the repository root with the expected image:

```sh
testbenches/phase_7/run.sh testbenches/phase_7/programs/matmul.s - testbenches/phase_7/programs/matmul.expected.hex
```

Replace `matmul` with `bubble_sort`, `binary_search`, `distance_sqrt`, or
`sobel`. `-` tells the runner to use the program's `.data` section as input.

The six array microprograms can be run the same way:

```sh
testbenches/phase_7/run.sh testbenches/phase_7/programs/add_354_int.s - testbenches/phase_7/programs/add_354_int.expected.hex
```

Use `add_354_float`, `mul_7_int`, `mul_7_float`, `compare_20_int`, or
`compare_20_float` in place of `add_354_int`. The average programs are
`average_int` and `average_float`.

| Program | Functionality | Expected output words |
| --- | --- | --- |
| `matmul.s` | 3x3 integer matrix multiplication using `mul` | C = `[30,24,18,84,69,57,138,114,90]` |
| `bubble_sort.s` | In-place signed 32-bit bubble sort | `[-11,-4,0,3,7,7,19,23]` |
| `binary_search.s` | Search a sorted signed array for a present and absent value | `[6,-1]` |
| `distance_sqrt.s` | Two Euclidean distances using RV32F single precision | `[0x40a00000,0x40a00000]` (5.0, 5.0) |
| `sobel.s` | 5x5 signed-intensity Sobel filter, output `abs(Gx)+abs(Gy)` | `[20,20,24,14,16,20,6,14,18]` |
| `add_354_int.s` / `add_354_float.s` | Add 354 or 354.0 to ten array elements | See matching expected images |
| `mul_7_int.s` / `mul_7_float.s` | Multiply ten elements by 7 or 7.0 | See matching expected images |
| `compare_20_int.s` / `compare_20_float.s` | Store 1 if the element is greater than 20, otherwise 0 | See matching expected images |
| `average_int.s` | Signed 32-bit average using RV32M `div` | `-2` (division truncates toward zero) |
| `average_float.s` | RV32F single-precision average, accumulated left to right | `0x43351ccd` (about 181.1125) |

Each `.expected.hex` file contains the full initialized data image with the
expected output values substituted at the output locations. The comparison
programs map equality with 20 to 0; the input arrays include values on both
sides of the threshold and equality cases.
