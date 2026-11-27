#!/usr/bin/env bash
set -euo pipefail

if (( $# != 1 )); then
    echo "Usage: $0 <cache_write_locality|cdb|cdb_arb|lsu|ooo_core|rat|rob|rs>" >&2
    exit 2
fi

name=$1
case "$name" in
    cache_write_locality|cdb|cdb_arb|lsu|ooo_core|rat|rob|rs) ;;
    *) echo "Unknown phase 7 unit: $name" >&2; exit 2 ;;
esac

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_root=$(cd "$script_dir/../.." && pwd)
for tool in iverilog vvp; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "Error: required tool '$tool' is not installed or not on PATH" >&2
        exit 127
    fi
done

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT
mapfile -t rtl_sources < <(find "$repo_root/submissions/phase_7" -type f -name '*.v' -print | sort)
iverilog -g2012 -s "${name}_tb" -o "$tmpdir/${name}_tb" \
    "${rtl_sources[@]}" "$script_dir/${name}_tb.v"
vvp "$tmpdir/${name}_tb"
