`timescale 1ns/1ps
`default_nettype none

// Exercises write hits from temporal (same address) and spatial (same line)
// locality. Each write miss is visible as a write-through transaction on the
// memory interface; a hit must not generate one.
module cache_write_locality_tb;
    localparam integer BLOCK_SIZE = 128;
    localparam integer CACHE_SIZE = 1;
    localparam integer NUM_WAYS = 2;
    localparam integer MEM_LATENCY = 3;
    localparam [31:0] BASE = 32'h10010000;

    reg clk = 1'b0;
    reg rst;
    reg ren;
    reg wen;
    reg [31:0] addr;
    reg [3:0] mask;
    reg [31:0] wdata;
    wire stall;
    wire [31:0] rdata;
    wire mem_rd;
    wire [31:0] mem_rd_addr;
    reg mem_valid;
    reg [BLOCK_SIZE*8-1:0] mem_rd_data;
    wire mem_wr;
    wire [31:0] mem_wr_addr;
    wire [BLOCK_SIZE*8-1:0] mem_wr_data;
    wire [BLOCK_SIZE-1:0] mem_wr_be;

    reg [BLOCK_SIZE*8-1:0] line_mem [0:31];
    reg [MEM_LATENCY-1:0] valid_pipe;
    reg [31:0] addr_pipe [0:MEM_LATENCY-1];
    integer writes_seen;
    integer expected_hits;
    integer actual_hits;
    integer failures;
    integer i;
    integer b;
    integer wait_cycles;
    integer wr_before;
    integer n;
    reg [31:0] test_addr;

    always #5 clk = ~clk;

    cache #(.NUM_WAYS(NUM_WAYS), .CACHE_SIZE(CACHE_SIZE),
            .BLOCK_SIZE(BLOCK_SIZE), .PREFETCH_EN(0)) dut (
        .i_clk(clk), .i_rst(rst), .i_ren(ren), .i_wen(wen), .i_addr(addr),
        .i_mask(mask), .i_wdata(wdata), .o_stall(stall), .o_rdata(rdata),
        .o_mem_rd(mem_rd), .o_mem_rd_addr(mem_rd_addr),
        .i_mem_valid(mem_valid), .i_mem_rd_data(mem_rd_data),
        .o_mem_wr(mem_wr), .o_mem_wr_addr(mem_wr_addr),
        .o_mem_wr_data(mem_wr_data), .o_mem_wr_be(mem_wr_be)
    );

    // Small deterministic backing memory, indexed by cache line address.
    always @(posedge clk) begin
        if (rst) begin
            valid_pipe <= {MEM_LATENCY{1'b0}};
            for (i = 0; i < MEM_LATENCY; i = i + 1)
                addr_pipe[i] <= 0;
            writes_seen <= 0;
        end else begin
            valid_pipe[0] <= mem_rd;
            if (mem_rd) addr_pipe[0] <= mem_rd_addr;
            for (i = 1; i < MEM_LATENCY; i = i + 1) begin
                valid_pipe[i] <= valid_pipe[i-1];
                addr_pipe[i] <= addr_pipe[i-1];
            end
            if (mem_wr) begin
                writes_seen <= writes_seen + 1;
                for (b = 0; b < BLOCK_SIZE; b = b + 1)
                    if (mem_wr_be[b])
                        line_mem[(mem_wr_addr - BASE) / BLOCK_SIZE][b*8 +: 8]
                            <= mem_wr_data[b*8 +: 8];
            end
        end
    end

    always @* begin
        mem_valid = valid_pipe[MEM_LATENCY-1];
        mem_rd_data = {BLOCK_SIZE*8{1'b0}};
        if (addr_pipe[MEM_LATENCY-1] >= BASE)
            mem_rd_data = line_mem[(addr_pipe[MEM_LATENCY-1] - BASE) / BLOCK_SIZE];
    end

    task write_and_check;
        input [31:0] a;
        input expected_hit;
        input [31:0] data;
        begin
            @(negedge clk);
            addr = a;
            mask = 4'b1111;
            wdata = data;
            wen = 1'b1;
            ren = 1'b0;
            wr_before = writes_seen;
            wait_cycles = 0;
            @(posedge clk); #1;
            while (stall && wait_cycles < 100) begin
                @(posedge clk); #1;
                wait_cycles = wait_cycles + 1;
            end
            if (stall) begin
                $display("FAIL timeout writing %08x", a);
                failures = failures + 1;
            end else if ((writes_seen - wr_before) != (expected_hit ? 0 : 1)) begin
                $display("FAIL %s write at %08x: memory writes delta=%0d",
                         expected_hit ? "hit" : "miss", a, writes_seen-wr_before);
                failures = failures + 1;
            end else begin
                if (expected_hit) actual_hits = actual_hits + 1;
                $display("PASS %s write at %08x", expected_hit ? "hit" : "miss", a);
            end
            @(negedge clk);
            wen = 1'b0;
            addr = 0;
        end
    endtask

    initial begin
        rst = 1; ren = 0; wen = 0; addr = 0; mask = 4'b1111; wdata = 0;
        failures = 0; actual_hits = 0; expected_hits = 15;
        writes_seen = 0; valid_pipe = 0;
        for (n = 0; n < 32; n = n + 1) line_mem[n] = {BLOCK_SIZE*8{1'b0}};
        repeat (3) @(posedge clk);
        @(negedge clk); rst = 0;

        // Compulsory miss establishes the line used by temporal and spatial tests.
        write_and_check(BASE, 1'b0, 32'hA0000000);

        // Five temporal hits: rewrite exactly the same word address.
        for (n = 0; n < 5; n = n + 1)
            write_and_check(BASE, 1'b1, 32'hA1000000 + n);

        // Ten spatial hits: distinct nearby words in the same 128-byte line.
        for (n = 1; n <= 10; n = n + 1)
            write_and_check(BASE + n*4, 1'b1, 32'hB0000000 + n);

        // Four more compulsory misses on separate lines, totaling 20 writes.
        for (n = 1; n <= 4; n = n + 1) begin
            test_addr = BASE + n*BLOCK_SIZE;
            write_and_check(test_addr, 1'b0, 32'hC0000000 + n);
        end

        if (actual_hits != expected_hits) begin
            $display("FAIL expected %0d cache hits, observed %0d", expected_hits, actual_hits);
            failures = failures + 1;
        end
        if (writes_seen != 5) begin
            $display("FAIL expected 5 write-through transactions, observed %0d", writes_seen);
            failures = failures + 1;
        end
        if (failures == 0) $display("cache_write_locality_tb PASS: 20 writes, 15 hits (5 temporal, 10 spatial)");
        else $display("cache_write_locality_tb FAIL: %0d errors", failures);
        $finish;
    end
endmodule

`default_nettype wire
