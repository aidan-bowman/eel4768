`default_nettype none
`define CLOG2(x) \
   (x <= 1) ? 0 : \
   (x <= 2) ? 1 : \
   (x <= 4) ? 2 : \
   (x <= 8) ? 3 : \
   (x <= 16) ? 4 : \
   (x <= 32) ? 5 : \
   (x <= 64) ? 6 : \
   (x <= 128) ? 7 : \
   (x <= 256) ? 8 : \
   (x <= 512) ? 9 : \
   (x <= 1024) ? 10 : \
   (x <= 2048) ? 11 : \
   (x <= 4096) ? 12 : \
   (x <= 8192) ? 13 : \
   (x <= 16384) ? 14 : \
   (x <= 32768) ? 15 : \
   (x <= 65536) ? 16 : \
   (x <= 131072) ? 17 : \
   (x <= 262144) ? 18 : \
   (x <= 524288) ? 19 : \
   (x <= 1048576) ? 20 : \
   (x <= 2097152) ? 21 : \
   (x <= 4194304) ? 22 : \
   (x <= 8388608) ? 23 : \
   (x <= 16777216) ? 24 : \
   (x <= 33554432) ? 25 : \
   (x <= 67108864) ? 26 : \
   (x <= 134217728) ? 27 : \
   (x <= 268435456) ? 28 : \
   (x <= 536870912) ? 29 : \
   (x <= 1073741824) ? 30 : \
   (x <= 1073741824) ? 30 : 31

// A set associative cache. `hart` instantiates two of them, one as the
// instruction cache and one as the data cache, and passes the same five
// parameters to both. The replacement, write, and prefetch rules are in
// `documentation/phase_5.pdf`.
module data_array
  #(
     parameter NUM_WAYS = 1,
     parameter CACHE_SIZE = 16,
     parameter BLOCK_SIZE = 128,
     parameter OFFSET_WIDTH = `CLOG2(BLOCK_SIZE),
     parameter SETIND_WIDTH = `CLOG2((CACHE_SIZE*1024) / (BLOCK_SIZE*NUM_WAYS)),
     parameter WAY_WIDTH = (NUM_WAYS <= 1) ? 1 : `CLOG2(NUM_WAYS),
     parameter NUM_SETS = (CACHE_SIZE*1024) / (BLOCK_SIZE*NUM_WAYS)
    ) (
       // global signals
        input wire                     i_clk,
        input wire                     i_rst,
       // CPU
        input wire [3:0]               i_mask,
        input wire [31:0]              i_wdata,
        output wire [31:0]             o_rdata,
       // cache
        input wire [OFFSET_WIDTH-1:0]  i_addr_offset,
       // cache controller
        input wire                     i_refill,
        input wire                     i_update,
       // main memory
        input wire [BLOCK_SIZE*8-1:0]  i_mem_rd_data,
        output wire [BLOCK_SIZE*8-1:0] o_mem_wr_data,
        input wire [SETIND_WIDTH-1:0] i_addr_setind,
        input wire [WAY_WIDTH-1:0] i_way
       );

    
    // Store each cache line as an array of 32-bit words.
    reg [31:0] block [0:NUM_SETS-1]
               [0:NUM_WAYS-1]
               [0:(BLOCK_SIZE/4)-1];

    // Read the selected word from the selected cache line.
    assign o_rdata =
                    block[i_addr_setind][i_way][i_addr_offset[OFFSET_WIDTH-1:2]];

    genvar word;
    generate
        for (word = 0; word < BLOCK_SIZE/4; word = word + 1) begin : gen_words

            // Expose the selected cache line for memory writeback.
            assign o_mem_wr_data[word*32 +: 32] =
                                                 block[i_addr_setind][i_way][word];

            always @(posedge i_clk) begin
                if (i_rst) begin
                    block[i_addr_setind][i_way][word] <= 32'b0;
                end else if (i_refill) begin
                    // Refill this statically generated word of the cache line.
                    block[i_addr_setind][i_way][word] <= i_mem_rd_data[word*32 +: 32];
                end else if (i_update && i_addr_offset[OFFSET_WIDTH-1:2] == word) begin
                    // Update enabled bytes in the selected word.

                    if (i_mask[0])
                      block[i_addr_setind][i_way][word][7:0]
                        <= i_wdata[7:0];

                    if (i_mask[1])
                      block[i_addr_setind][i_way][word][15:8]
                        <= i_wdata[15:8];

                    if (i_mask[2])
                      block[i_addr_setind][i_way][word][23:16]
                        <= i_wdata[23:16];

                    if (i_mask[3])
                      block[i_addr_setind][i_way][word][31:24]
                        <= i_wdata[31:24];
                end
            end
        end
    endgenerate
endmodule // data_array

`default_nettype wire
`undef CLOG2
