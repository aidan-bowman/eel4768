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
module cache
  #(
    // Replacement policy: 0 = LRU, 1 = PLRU.
     parameter EVICT_POLICY = 0,
    // Lines per set: 1    = direct mapped, the number of lines = fully associative.
     parameter NUM_WAYS = 1,
    // Data capacity in KB. Tags, valid bits and dirty bits are not counted.
     parameter CACHE_SIZE = 16,
    // Bytes per line.
     parameter BLOCK_SIZE = 128,
    // Next-line prefetch on a load miss: 1 = on, 0 = off.
     parameter PREFETCH_EN = 0,
    // these aren't part of the skeleton given to us
    // for address splitting.
     parameter OFFSET_WIDTH = `CLOG2(BLOCK_SIZE),
     parameter SETIND_WIDTH = `CLOG2((CACHE_SIZE*1024) / (BLOCK_SIZE*NUM_WAYS)),
     parameter TAG_WIDTH = 32 - OFFSET_WIDTH - SETIND_WIDTH,
     parameter WAY_WIDTH = (NUM_WAYS <= 1) ? 1 : `CLOG2(NUM_WAYS),
     parameter NUM_SETS = (CACHE_SIZE*1024) / (BLOCK_SIZE*NUM_WAYS)
    ) (
       // Global clock.
        input wire                     i_clk,
       // Synchronous active-high reset.
        input wire                     i_rst,
       // CPU side: the phase 4 data memory port, plus `o_ready` to stall the
       // pipeline while the cache waits on main memory. How the cache tells the
       // pipeline to stall is up to you, so you can change these ports.
        input wire                     i_ren,
        input wire                     i_wen,
        input wire [31:0]              i_addr,
        input wire [ 3:0]              i_mask,
        input wire [31:0]              i_wdata,
        output wire                    o_stall,
        output wire [31:0]             o_rdata,
       // Memory side: one whole line (BLOCK_SIZE bytes) per transfer.
       //
       // Line read request, high for one cycle per request.
        output wire                    o_mem_rd,
       // Line-aligned address of the line to read.
        output wire [31:0]             o_mem_rd_addr,
       // High for one cycle when a requested line arrives. Memory answers
       // requests in order, after a delay set by the testbench: wait for this
       // signal instead of counting cycles.
        input wire                     i_mem_valid,
       // The whole line, valid while `i_mem_valid` is high.
        input wire [BLOCK_SIZE*8-1:0]  i_mem_rd_data,
       // Line write, high for one cycle per write. Memory applies it on that
       // clock edge.
        output wire                    o_mem_wr,
       // Line-aligned address of the write.
        output wire [31:0]             o_mem_wr_addr,
       // Write data, in place within the line.
        output wire [BLOCK_SIZE*8-1:0] o_mem_wr_data,
       // One bit per byte: all ones for a dirty write-back, only the stored
       // bytes for a write-through.
        output wire [BLOCK_SIZE-1:0] o_mem_wr_be
       );
    
    wire [OFFSET_WIDTH-1:0] i_addr_offset;
    wire [SETIND_WIDTH-1:0] i_addr_setind;
    wire [ TAG_WIDTH-1:0]   i_addr_tag;

    assign i_addr_offset = i_addr[OFFSET_WIDTH-1 : 0];
    assign i_addr_setind = i_addr[OFFSET_WIDTH + SETIND_WIDTH-1 : OFFSET_WIDTH];
    assign i_addr_tag = i_addr[31 : SETIND_WIDTH+OFFSET_WIDTH];

    // Internal connections between the cache modules.
    wire                  refill;
    wire                  update;
    wire [WAY_WIDTH-1:0]  way;
    wire                  store_miss_write;

    wire                  mem_rd;
    wire                  mem_wr;
    wire [31:0]           mem_wr_addr;
    wire [BLOCK_SIZE-1:0] mem_wr_be;
    wire [31:0]           data_rdata;
    wire [BLOCK_SIZE*8-1:0] data_mem_wr_data;
    wire [SETIND_WIDTH-1:0] data_setind;
    wire [OFFSET_WIDTH-1:0] data_offset;

    wire [3:0]              store_mask;
    wire [31:0]             store_data;
    wire [OFFSET_WIDTH-1:0] store_offset;
    
    // Connect the cache controller.
    cache_controller
      #(
        .NUM_WAYS(NUM_WAYS),
        .CACHE_SIZE(CACHE_SIZE),
        .BLOCK_SIZE(BLOCK_SIZE),
        .OFFSET_WIDTH(OFFSET_WIDTH),
        .SETIND_WIDTH(SETIND_WIDTH),
        .TAG_WIDTH(TAG_WIDTH),
        .WAY_WIDTH(WAY_WIDTH)
        ) controller (
                      .i_clk(i_clk),
                      .i_rst(i_rst),
                      .i_ren(i_ren),
                      .i_wen(i_wen),
                      .o_stall(o_stall),
                      .o_store_miss(store_miss_write),
                      .i_addr_setind(i_addr_setind),
                      .i_addr_tag(i_addr_tag),
                      .i_addr_offset(i_addr_offset),
                      .i_mask(i_mask),
                      .i_wdata(i_wdata),
                      .o_way(way),
                      .o_store_mask(store_mask),
                      .o_store_data(store_data),
                      .o_store_offset(store_offset),
                      .o_refill(refill),
                      .o_update(update),
                      .o_data_setind(data_setind),
                      .o_data_offset(data_offset),
                      .o_mem_rd(o_mem_rd),
                      .o_mem_rd_addr(o_mem_rd_addr),
                      .i_mem_valid(i_mem_valid),
                      .o_mem_wr(o_mem_wr),
                      .o_mem_wr_addr(o_mem_wr_addr),
                      .o_mem_wr_be(o_mem_wr_be));

    // Connect the cache data array.
    data_array
      #(
        .NUM_WAYS(NUM_WAYS),
        .CACHE_SIZE(CACHE_SIZE),
        .BLOCK_SIZE(BLOCK_SIZE),
        .OFFSET_WIDTH(OFFSET_WIDTH),
        .SETIND_WIDTH(SETIND_WIDTH),
        .WAY_WIDTH(WAY_WIDTH),
        .NUM_SETS(NUM_SETS)
        ) data_storage (
                        .i_clk(i_clk),
                        .i_rst(i_rst),
                        .i_mask(store_miss_write ? store_mask : i_mask),
                        .i_wdata(store_miss_write ? store_data : i_wdata),
                        .o_rdata(data_rdata),
                        .i_addr_offset(data_offset),
                        .i_refill(refill),
                        .i_update(update),
                        .i_mem_rd_data(i_mem_rd_data),
                        .o_mem_wr_data(data_mem_wr_data),
                        .i_addr_setind(data_setind),
                        .i_way(way)
                        );

    // Return data from the selected cache line.
    assign o_rdata = data_rdata;

    // Forward the selected cache line for memory writeback.
    // Place each source byte into its statically selected line byte lane.
    wire [BLOCK_SIZE*8-1:0] store_miss_data;
    genvar store_byte;
    generate
        for (store_byte = 0; store_byte < BLOCK_SIZE; store_byte = store_byte + 1) begin : gen_store_data
            wire from_lane0;
            wire from_lane1;
            wire from_lane2;
            wire from_lane3;
            if (store_byte < BLOCK_SIZE) begin : gen_lane0
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = store_byte;
                assign from_lane0 = store_mask[0] && (store_offset == BYTE_OFFSET);
            end
            if (store_byte >= 1 && store_byte < BLOCK_SIZE) begin : gen_lane1
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = store_byte - 1;
                assign from_lane1 = store_mask[1] && (store_offset == BYTE_OFFSET);
            end else begin : gen_no_lane1
                assign from_lane1 = 1'b0;
            end
            if (store_byte >= 2 && store_byte < BLOCK_SIZE) begin : gen_lane2
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = store_byte - 2;
                assign from_lane2 = store_mask[2] && (store_offset == BYTE_OFFSET);
            end else begin : gen_no_lane2
                assign from_lane2 = 1'b0;
            end
            if (store_byte >= 3 && store_byte < BLOCK_SIZE) begin : gen_lane3
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = store_byte - 3;
                assign from_lane3 = store_mask[3] && (store_offset == BYTE_OFFSET);
            end else begin : gen_no_lane3
                assign from_lane3 = 1'b0;
            end
            assign store_miss_data[store_byte*8 +: 8] =
                from_lane0 ? store_data[7:0] :
                from_lane1 ? store_data[15:8] :
                from_lane2 ? store_data[23:16] :
                from_lane3 ? store_data[31:24] : 8'b0;
        end
    endgenerate

    assign o_mem_wr_data = store_miss_write ? store_miss_data : data_mem_wr_data;

endmodule // cache

`default_nettype wire
`undef CLOG2
