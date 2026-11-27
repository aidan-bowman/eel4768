#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "Usage: $0 <program.s> [input-dmem.hex [expected-dmem.hex]]" >&2
    echo "Hex files contain one 32-bit word per line; omitted data images default to the program's .data section." >&2
}

if (( $# < 1 || $# > 3 )); then
    usage
    exit 2
fi

program=$(realpath "$1")
input_dmem=${2:-}
expected_dmem=${3:-}
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$script_dir/../.." && pwd)

for tool in python3 iverilog vvp; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Error: required tool '$tool' is not installed or not on PATH" >&2
        exit 127
    fi
done

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

python3 "$script_dir/assembler.py" "$program" -o "$tmpdir/program"
if [[ -n "$input_dmem" && "$input_dmem" != "-" ]]; then
    cp "$(realpath "$input_dmem")" "$tmpdir/input.hex"
else
    cp "$tmpdir/program_data.hex" "$tmpdir/input.hex"
fi
if [[ ! -s "$tmpdir/input.hex" ]]; then
    printf '00000000\n' > "$tmpdir/input.hex"
fi

if [[ -n "$expected_dmem" ]]; then
    cp "$(realpath "$expected_dmem")" "$tmpdir/expected.hex"
else
    cp "$tmpdir/input.hex" "$tmpdir/expected.hex"
fi

mapfile -t rtl_sources < <(find "$repo_root/submissions/phase_7" -type f -name '*.v' -print | sort)
iverilog -g2012 -s hart_tb -o "$tmpdir/hart_tb" \
    "${rtl_sources[@]}" "$script_dir/hart_tb.v"
vvp "$tmpdir/hart_tb" \
    "+PROGRAM=$tmpdir/program.hex" "+DMEM=$tmpdir/input.hex" "+EXPECTED=$tmpdir/expected.hex" \
    "+WAVE=$tmpdir/wave.vcd"

wave_dir="$repo_root/tests/phase_7"
mkdir -p "$wave_dir"
cp "$tmpdir/wave.vcd" "$wave_dir/$(basename "$program" .s).vcd"
