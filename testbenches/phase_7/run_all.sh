#!/usr/bin/env bash
set -euo pipefail

program_dir="testbenches/phase_7/programs"
runner="testbenches/phase_7/run.sh"

for source in "$program_dir"/*.s; do
    [[ -e "$source" ]] || { echo "No .s programs found in $program_dir" >&2; exit 1; }

    name=$(basename "$source" .s)
    expected="$program_dir/$name.expected.hex"

    printf '\n\n\033[1;36m========== Running: %s ==========\033[0m\n\n' "$name"
    "$runner" "$source" - "$expected"
done
