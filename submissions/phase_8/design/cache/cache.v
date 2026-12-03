`default_nettype none

module cache #(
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
    // Storage geometry shared with hart.
    parameter SRAM_SETS = CACHE_SIZE*1024 / (BLOCK_SIZE*NUM_WAYS),
    parameter SRAM_SET_W = SRAM_SETS > 1 ? $clog2(SRAM_SETS) : 1,
    parameter SRAM_LINE_W = SRAM_SETS*NUM_WAYS > 1 ? $clog2(SRAM_SETS*NUM_WAYS) : 1,
    parameter SRAM_WAY_W = NUM_WAYS > 1 ? $clog2(NUM_WAYS) : 1,
    parameter SRAM_TAG_W = 32 - $clog2(BLOCK_SIZE) - $clog2(SRAM_SETS),
    parameter SRAM_META_W = NUM_WAYS*(SRAM_TAG_W + 2 + SRAM_WAY_W)
) (
    input wire [SRAM_SETS*NUM_WAYS*BLOCK_SIZE*8-1:0] i_sram_data,
    output wire o_sram_data_we,
    output wire [SRAM_LINE_W-1:0] o_sram_data_waddr,
    output wire [BLOCK_SIZE*8-1:0] o_sram_data_wdata,
    input wire [SRAM_SETS*SRAM_META_W-1:0] i_sram_meta,
    output wire o_sram_meta_we,
    output wire [SRAM_SET_W-1:0] o_sram_meta_waddr,
    output wire [SRAM_META_W-1:0] o_sram_meta_wdata,
    input wire i_clk,
    input wire i_rst,
    input wire i_ren,
    input wire i_wen,
    input wire [31:0] i_addr,
    input wire [3:0] i_mask,
    input wire [31:0] i_wdata,
    output wire o_stall,
    output wire [31:0] o_rdata,
    output wire o_mem_rd,
    output wire [31:0] o_mem_rd_addr,
    input wire i_mem_valid,
    input wire [BLOCK_SIZE*8-1:0] i_mem_rd_data,
    output wire o_mem_wr,
    output wire [31:0] o_mem_wr_addr,
    output wire [BLOCK_SIZE*8-1:0] o_mem_wr_data,
    output wire [BLOCK_SIZE-1:0] o_mem_wr_be
);

    localparam OFFSET_WIDTH = $clog2(BLOCK_SIZE);

    wire [OFFSET_WIDTH-1:0] i_addr_offset;
    wire [SRAM_SET_W-1:0] i_addr_setind;
    wire [ SRAM_TAG_W-1:0]   i_addr_tag;

    assign i_addr_offset = i_addr[OFFSET_WIDTH-1 : 0];
    assign i_addr_setind = SRAM_SETS > 1 ? i_addr[OFFSET_WIDTH +: SRAM_SET_W] : 1'b0;
    assign i_addr_tag = i_addr[31 -: SRAM_TAG_W];

    // Internal connections between the cache modules.
    wire                  refill;
    wire                  update;
    wire [SRAM_WAY_W-1:0]  way;
    wire                  store_miss_write;

    wire [SRAM_SET_W-1:0] data_setind;
    wire [OFFSET_WIDTH-1:0] data_offset;

    wire [3:0]              store_mask;
    wire [31:0]             store_data;
    wire [OFFSET_WIDTH-1:0] store_offset;

    // Connect the cache controller.
    cache_controller #(
        .NUM_WAYS(NUM_WAYS),
        .BLOCK_SIZE(BLOCK_SIZE),
        .OFFSET_WIDTH(OFFSET_WIDTH),
        .NUM_SETS(SRAM_SETS),
        .SETIND_WIDTH(SRAM_SET_W),
        .TAG_WIDTH(SRAM_TAG_W),
        .WAY_WIDTH(SRAM_WAY_W),
        .SRAM_META_W(SRAM_META_W)
    ) controller (
        .i_sram_meta(i_sram_meta),
        .o_sram_meta_we(o_sram_meta_we),
        .o_sram_meta_waddr(o_sram_meta_waddr),
        .o_sram_meta_wdata(o_sram_meta_wdata),
        .i_addr(i_addr),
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
        .o_mem_wr_be(o_mem_wr_be)
    );

    // Address the external data by set and way. Merge stores into the old
    // line so a byte or halfword write preserves every other byte.
    wire [BLOCK_SIZE*8-1:0] selected_line;
    wire [BLOCK_SIZE*8-1:0] updated_line;
    wire [3:0] write_mask = store_miss_write ? store_mask : i_mask;
    wire [31:0] write_data = store_miss_write ? store_data : i_wdata;

    assign o_sram_data_waddr = data_setind * NUM_WAYS + way;
    assign selected_line = i_sram_data[o_sram_data_waddr * (BLOCK_SIZE*8) +: BLOCK_SIZE*8];
    assign o_sram_data_we = !i_rst && (refill || update);
    assign o_sram_data_wdata = refill ? i_mem_rd_data : updated_line;
    assign o_rdata = selected_line[(data_offset >> 2)*32 +: 32];

    genvar word, lane;
    generate
        for (word = 0; word < BLOCK_SIZE/4; word = word + 1) begin : gen_word
            for (lane = 0; lane < 4; lane = lane + 1) begin : gen_byte
                assign updated_line[word*32 + lane*8 +: 8] =
                    (update && (data_offset >> 2) == word && write_mask[lane]) ?
                    write_data[lane*8 +: 8] : selected_line[word*32 + lane*8 +: 8];
            end
        end
    endgenerate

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

    assign o_mem_wr_data = store_miss_write ? store_miss_data : selected_line;

endmodule // cache

`default_nettype wire
