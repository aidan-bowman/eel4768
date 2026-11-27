`timescale 1ns/1ps
`default_nettype none

// File-driven phase 7 processor testbench.
// Usage: vvp hart_tb +PROGRAM=program.hex +DMEM=input.hex +EXPECTED=expected.hex
module hart_tb;
    parameter BLOCK_SIZE = 16;       // bytes per cache line
    parameter CACHE_SIZE = 4;        // cache capacity in bytes, per cache.v
    parameter NUM_WAYS = 1;
    parameter IMEM_WORDS = 4096;
    parameter DMEM_WORDS = 16384;
    parameter MAX_CYCLES = 1000000;
    localparam [31:0] IMEM_BASE = 32'h00400000;
    localparam [31:0] DMEM_BASE = 32'h10010000;

    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    wire [31:0] imem_raddr;
    wire [31:0] imem_rdata;
    wire mem_rd, mem_wr;
    wire [31:0] mem_rd_addr, mem_wr_addr;
    wire [BLOCK_SIZE*8-1:0] mem_rd_data, mem_wr_data;
    wire [BLOCK_SIZE-1:0] mem_wr_be;
    reg mem_valid = 1'b0;
    reg [31:0] pending_addr = 32'b0;
    reg pending_valid = 1'b0;
    wire retire_valid, retire_halt;
    wire [31:0] retire_pc, retire_inst;
    wire retire_dmem_wen;
    wire [31:0] retire_dmem_addr, retire_dmem_wdata;
    wire [3:0] retire_dmem_mask;

    reg [31:0] imem [0:IMEM_WORDS-1];
    reg [31:0] dmem [0:DMEM_WORDS-1];
    reg [31:0] observed_dmem [0:DMEM_WORDS-1];
    reg [31:0] expected_dmem [0:DMEM_WORDS-1];
    integer i, b, idx, retire_lane, retire_idx, cycles, mismatches;
    reg halted;
    reg [8*256-1:0] program_file, input_file, expected_file;
    reg [8*256-1:0] wave_file;

    hart #(
        .RESET_ADDR(IMEM_BASE), .BLOCK_SIZE(BLOCK_SIZE), .CACHE_SIZE(CACHE_SIZE),
        .NUM_WAYS(NUM_WAYS)
    ) dut (
        .i_clk(clk), .i_rst(rst), .o_imem_raddr(imem_raddr), .i_imem_rdata(imem_rdata),
        .i_mem_ready(1'b1), .i_mem_valid(mem_valid), .i_mem_rd_data(mem_rd_data),
        .o_mem_rd(mem_rd), .o_mem_wr(mem_wr), .o_mem_rd_addr(mem_rd_addr),
        .o_mem_wr_addr(mem_wr_addr), .o_mem_wr_data(mem_wr_data), .o_mem_wr_be(mem_wr_be),
        .o_retire_valid(retire_valid), .o_retire_halt(retire_halt),
        .o_retire_pc(retire_pc), .o_retire_inst(retire_inst),
        .o_retire_trap(), .o_retire_rs1_raddr(), .o_retire_rs2_raddr(),
        .o_retire_rs1_rdata(), .o_retire_rs2_rdata(), .o_retire_rd_waddr(),
        .o_retire_rd_wdata(), .o_retire_dmem_addr(retire_dmem_addr),
        .o_retire_dmem_mask(retire_dmem_mask), .o_retire_dmem_ren(),
        .o_retire_dmem_wen(retire_dmem_wen), .o_retire_dmem_rdata(),
        .o_retire_dmem_wdata(retire_dmem_wdata), .o_retire_next_pc(), .o_complete_valid(),
        .o_complete_tag(), .o_complete_rd(), .o_complete_value(), .o_complete_pc(),
        .o_retire_frs1_raddr(), .o_retire_frs1_rdata(), .o_retire_frs2_raddr(),
        .o_retire_frs2_rdata(), .o_retire_frs3_raddr(), .o_retire_frs3_rdata(),
        .o_retire_frd_wen(), .o_retire_frd_waddr(), .o_retire_frd_wdata(), .o_retire_fflags()
    );

    function integer imem_index(input [31:0] addr);
        begin
            if (addr < IMEM_BASE || addr >= IMEM_BASE + IMEM_WORDS*4) imem_index = -1;
            else imem_index = (addr - IMEM_BASE) >> 2;
        end
    endfunction

    function integer dmem_index(input [31:0] addr);
        begin
            if (addr < DMEM_BASE || addr >= DMEM_BASE + DMEM_WORDS*4) dmem_index = -1;
            else dmem_index = (addr - DMEM_BASE) >> 2;
        end
    endfunction

    assign imem_rdata = (imem_index(imem_raddr) >= 0) ? imem[imem_index(imem_raddr)] : 32'h00000013;

    // One-cycle memory response. Cache write-through and writeback transfers
    // update byte-addressed main memory on the requesting clock edge.
    always @(posedge clk) begin
        if (rst) begin
            pending_valid <= 1'b0;
            pending_addr <= 32'b0;
            mem_valid <= 1'b0;
        end else begin
            mem_valid <= pending_valid;
            pending_valid <= mem_rd;
            if (mem_rd) pending_addr <= mem_rd_addr;
            if (mem_wr) begin
                for (b = 0; b < BLOCK_SIZE; b = b + 1) begin
                    idx = dmem_index(mem_wr_addr + b);
                    if (mem_wr_be[b] && idx >= 0)
                        dmem[idx][((mem_wr_addr+b)&3)*8 +: 8] <= mem_wr_data[b*8 +: 8];
                end
            end
            // Retire outputs describe committed architectural stores. Cache
            // lines may remain dirty/resident at ebreak, so compare against
            // this architectural view rather than requiring a cache flush.
            if (retire_valid && retire_dmem_wen) begin
                for (retire_lane = 0; retire_lane < 4; retire_lane = retire_lane + 1) begin
                    retire_idx = dmem_index(retire_dmem_addr + retire_lane);
                    if (retire_dmem_mask[retire_lane] && retire_idx >= 0)
                        observed_dmem[retire_idx][((retire_dmem_addr+retire_lane)&3)*8 +: 8]
                            <= retire_dmem_wdata[retire_lane*8 +: 8];
                end
            end
        end
    end

    genvar lane;
    generate for (lane = 0; lane < BLOCK_SIZE; lane = lane + 1) begin: read_lanes
        wire [31:0] byte_addr = pending_addr + lane;
        wire [31:0] word_value;
        assign word_value = (dmem_index(byte_addr) >= 0) ? dmem[dmem_index(byte_addr)] : 32'b0;
        assign mem_rd_data[lane*8 +: 8] = word_value[(byte_addr & 3)*8 +: 8];
    end endgenerate

    initial begin
        if (!$value$plusargs("PROGRAM=%s", program_file)) program_file = "program.hex";
        if (!$value$plusargs("DMEM=%s", input_file)) input_file = "dmem.hex";
        if (!$value$plusargs("EXPECTED=%s", expected_file)) expected_file = "expected.hex";
        if (!$value$plusargs("WAVE=%s", wave_file)) wave_file = "phase_7.vcd";
        $dumpfile(wave_file);
        $dumpvars(0, hart_tb);
        for (i = 0; i < IMEM_WORDS; i = i + 1) imem[i] = 32'h00000013;
        for (i = 0; i < DMEM_WORDS; i = i + 1) begin
            dmem[i] = 32'b0;
            observed_dmem[i] = 32'b0;
            expected_dmem[i] = 32'b0;
        end
        $display("Loading program: %0s", program_file);
        $readmemh(program_file, imem);
        $display("Loading input memory: %0s", input_file);
        $readmemh(input_file, dmem);
        $readmemh(input_file, observed_dmem);
        $display("Loading expected memory: %0s", expected_file);
        $readmemh(expected_file, expected_dmem);

        cycles = 0;
        halted = 1'b0;
        repeat (5) @(posedge clk);
        @(negedge clk) rst = 1'b0;
        while (cycles < MAX_CYCLES && !halted) begin
            @(posedge clk);
            cycles = cycles + 1;
            if (retire_valid && retire_halt) begin
                halted = 1'b1;
                $display("Processor ebreak at pc=%08x after %0d cycles", retire_pc, cycles);
            end
        end
        if (!halted) begin
            $display("FAIL: timed out after %0d cycles without ebreak", MAX_CYCLES);
            $finish;
        end

        repeat (4) @(posedge clk);
        mismatches = 0;
        for (i = 0; i < DMEM_WORDS; i = i + 1) begin
            if (observed_dmem[i] !== expected_dmem[i]) begin
                if (mismatches < 20)
                    $display("Mismatch dmem[%0d] @ %08x: got %08x expected %08x",
                             i, DMEM_BASE + i*4, observed_dmem[i], expected_dmem[i]);
                mismatches = mismatches + 1;
            end
        end
        if (mismatches == 0) begin
            $display("PASS: data memory matches expected output (%0d words checked)", DMEM_WORDS);
        end else begin
            $display("FAIL: %0d data-memory mismatches; nonzero memory dump follows (zero words omitted)", mismatches);
            for (i = 0; i < DMEM_WORDS; i = i + 1)
                if (observed_dmem[i] !== 32'b0 || expected_dmem[i] !== 32'b0)
                    $display("%08x: %08x (expected %08x)",
                             DMEM_BASE + i*4, observed_dmem[i], expected_dmem[i]);
        end
        $finish;
    end
endmodule

`default_nettype wire
