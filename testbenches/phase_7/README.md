# Phase 7 assembly runner

Run a module-level testbench with:

```sh
testbenches/phase_7/run_unit.sh cdb
```

Supported units are `cache_write_locality`, `cdb`, `cdb_arb`, `lsu`,
`ooo_core`, `rat`, `rob`, and `rs`.

Run a program with:

```sh
testbenches/phase_7/run.sh path/to/program.s
```

The runner assembles the source, compiles the phase 7 RTL and `hart_tb.v`, and
executes the processor. Programs should end in `ebreak`. The assembler supports
the implemented RV32I integer instructions, RV32M arithmetic, selected RV32F
single-precision operations (`flw`, `fsw`, `fadd.s`, `fsub.s`, `fmul.s`,
`fdiv.s`, `fsqrt.s`, `feq.s`, `flt.s`, and `fle.s`), plus `.text`, `.data`, `.word`,
`.byte`, `.zero`, and labels. It
does not expand pseudo-instructions such as `li`, `la`, `mv`, `j`, or `ret`.

The assembler's `.data` section initializes dmem. To supply a separate input
image and expected final dmem image, pass word-oriented hex files:

```sh
testbenches/phase_7/run.sh path/to/program.s path/to/input.hex path/to/expected.hex
```

Each memory file has one 32-bit word per line, with the first word at
`0x10010000`. Use `-` for the input argument to keep the program's `.data`
image while supplying only an expected image, for example
`run.sh program.s - expected.hex`. If expected memory is omitted, the input
image is also used as the expected image. The runner keeps generated files in a
temporary directory.
