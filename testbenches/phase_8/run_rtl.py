"""Run the course Phase 8 retire-trace checks using local Icarus Verilog."""

import sys
from pathlib import Path
from tempfile import TemporaryDirectory

PHASE = Path(__file__).resolve().parents[2] / "submissions" / "phase_8"
sys.dont_write_bytecode = True
sys.path.insert(0, str(PHASE / "source" / "flow"))

from run_flow import CACHE_PARAMS, HART_PARAMS, collect_design, rtl_step, write_tb_includes


def main():
    block_size = HART_PARAMS["BLOCK_SIZE"]
    ways = CACHE_PARAMS["NUM_WAYS"]
    sets = CACHE_PARAMS["CACHE_SIZE"] * 1024 // (block_size * ways)
    tag_width = 32 - (block_size - 1).bit_length() - (sets - 1).bit_length()
    arrays = {
        "data": {
            "entries": sets * ways,
            "width": block_size * 8,
            "addr_bits": max(1, (sets * ways - 1).bit_length()),
        },
        "meta": {
            "entries": sets,
            "width": ways * (tag_width + 2 + max(1, (ways - 1).bit_length())),
            "addr_bits": max(1, (sets - 1).bit_length()),
        },
    }
    with TemporaryDirectory(prefix="eel4768_phase8_") as directory:
        work = Path(directory)
        write_tb_includes(arrays, work / "tb")
        (work / "tb" / "optional_ports.vh").write_text(
            "        .i_mem_ready(i_mem_ready),\n", encoding="ascii"
        )
        rtl_step(collect_design(PHASE / "design"), work)


if __name__ == "__main__":
    main()
