`default_nettype none
// Cache controller with generated per-way selection and per-line metadata.
module cache_controller #(
    parameter NUM_WAYS = 1,
    parameter BLOCK_SIZE = 128,
    parameter OFFSET_WIDTH = $clog2(BLOCK_SIZE),
    parameter NUM_SETS = 128,
    parameter SETIND_WIDTH = NUM_SETS > 1 ? $clog2(NUM_SETS) : 1,
    parameter TAG_WIDTH = 32 - OFFSET_WIDTH - $clog2(NUM_SETS),
    parameter WAY_WIDTH = NUM_WAYS > 1 ? $clog2(NUM_WAYS) : 1,
    parameter SRAM_META_W = NUM_WAYS*(TAG_WIDTH + 2 + WAY_WIDTH)
) (
    input wire [NUM_SETS*SRAM_META_W-1:0] i_sram_meta,
    output wire o_sram_meta_we,
    output wire [SETIND_WIDTH-1:0] o_sram_meta_waddr,
    output wire [SRAM_META_W-1:0] o_sram_meta_wdata,
    input wire [31:0] i_addr,
    input wire i_clk,
    input wire i_rst,
    input wire i_ren,
    input wire i_wen,
    output wire o_stall,
    output wire o_store_miss,
    input wire [SETIND_WIDTH-1:0] i_addr_setind,
    input wire [TAG_WIDTH-1:0] i_addr_tag,
    input wire [OFFSET_WIDTH-1:0] i_addr_offset,
    input wire [3:0] i_mask,
    input wire [31:0] i_wdata,
    output wire [WAY_WIDTH-1:0] o_way,
    output wire [3:0] o_store_mask,
    output wire [31:0] o_store_data,
    output wire [OFFSET_WIDTH-1:0] o_store_offset,
    output wire o_refill,
    output wire o_update,
    output wire [SETIND_WIDTH-1:0] o_data_setind,
    output wire [OFFSET_WIDTH-1:0] o_data_offset,
    output wire o_mem_rd,
    output wire [31:0] o_mem_rd_addr,
    input wire i_mem_valid,
    output wire o_mem_wr,
    output wire [31:0] o_mem_wr_addr,
    output wire [BLOCK_SIZE-1:0] o_mem_wr_be
);
    localparam WAY_META_W = TAG_WIDTH + 2 + WAY_WIDTH;
    localparam LINE_ADDR_WIDTH = 32 - OFFSET_WIDTH;
    localparam SET_BITS = LINE_ADDR_WIDTH - TAG_WIDTH;
    wire [TAG_WIDTH-1:0] tag [0:NUM_WAYS-1];
    wire dirty [0:NUM_WAYS-1];
    wire valid [0:NUM_WAYS-1];
    wire [WAY_WIDTH-1:0] lru_age [0:NUM_WAYS-1];

    // Request and refill state.
    localparam IDLE = 3'd0;
    localparam WRITEBACK = 3'd1;
    localparam READ_REQ = 3'd2;
    localparam WAIT_MEM = 3'd3;
    localparam STORE_MISS = 3'd4;
    localparam STORE_DONE = 3'd5;

    reg [2:0] state;
    reg [WAY_WIDTH-1:0] miss_way;
    reg [TAG_WIDTH-1:0] victim_tag;
    reg [31:0] miss_addr;
    reg [3:0] miss_mask;
    reg [31:0] miss_wdata;
    reg miss_is_store;
    reg store_completed;

    wire hit;
    wire [WAY_WIDTH-1:0] hit_way;
    wire [WAY_WIDTH-1:0] victim_way;
    wire victim_invalid;
    wire [BLOCK_SIZE-1:0] store_miss_be;
    wire [NUM_WAYS-1:0] way_hit;

    // Hit selection preserves the original highest-matching-way priority.
    wire [WAY_WIDTH-1:0] hit_way_chain [0:NUM_WAYS];
    assign hit_way_chain[0] = {WAY_WIDTH{1'b0}};
    assign hit = |way_hit;
    assign hit_way = hit_way_chain[NUM_WAYS];

    genvar way_g;
    generate
        for (way_g = 0; way_g < NUM_WAYS; way_g = way_g + 1) begin : gen_hit_way
            localparam [WAY_WIDTH-1:0] WAY_NUMBER = way_g;
            assign way_hit[way_g] = valid[way_g] &&
                                    (tag[way_g] == i_addr_tag);
            assign hit_way_chain[way_g+1] = way_hit[way_g] ? WAY_NUMBER : hit_way_chain[way_g];
        end
    endgenerate

    // Victim selection first chooses the lowest-numbered invalid way. If all
    // ways are valid, an age chain selects the largest LRU age (later on ties).
    wire [NUM_WAYS:0] invalid_seen;
    wire [WAY_WIDTH-1:0] invalid_way_chain [0:NUM_WAYS];
    wire [WAY_WIDTH-1:0] max_age_chain [0:NUM_WAYS];
    wire [WAY_WIDTH-1:0] max_age_way_chain [0:NUM_WAYS];
    assign invalid_seen[0] = 1'b0;
    assign invalid_way_chain[0] = {WAY_WIDTH{1'b0}};
    assign max_age_chain[0] = {WAY_WIDTH{1'b0}};
    assign max_age_way_chain[0] = {WAY_WIDTH{1'b0}};

    genvar victim_g;
    generate
        for (victim_g = 0; victim_g < NUM_WAYS; victim_g = victim_g + 1) begin : gen_victim
            localparam [WAY_WIDTH-1:0] WAY_NUMBER = victim_g;
            assign invalid_seen[victim_g+1] = invalid_seen[victim_g] ||
                                               !valid[victim_g];
            assign invalid_way_chain[victim_g+1] =
                (!invalid_seen[victim_g] && !valid[victim_g]) ?
                WAY_NUMBER : invalid_way_chain[victim_g];
            if (victim_g == 0) begin : gen_first_age
                assign max_age_chain[victim_g+1] = lru_age[victim_g];
                assign max_age_way_chain[victim_g+1] = WAY_NUMBER;
            end else begin : gen_next_age
                assign max_age_chain[victim_g+1] =
                    (lru_age[victim_g] >= max_age_chain[victim_g]) ?
                    lru_age[victim_g] : max_age_chain[victim_g];
                assign max_age_way_chain[victim_g+1] =
                    (lru_age[victim_g] >= max_age_chain[victim_g]) ?
                    WAY_NUMBER : max_age_way_chain[victim_g];
            end
        end
    endgenerate

    assign victim_invalid = invalid_seen[NUM_WAYS];
    assign victim_way = victim_invalid ? invalid_way_chain[NUM_WAYS] :
                                         max_age_way_chain[NUM_WAYS];

    // Store-miss byte enables are decoded per output byte with static indices.
    genvar byte_g;
    generate
        for (byte_g = 0; byte_g < BLOCK_SIZE; byte_g = byte_g + 1) begin : gen_store_be
            wire from_byte0;
            wire from_byte1;
            wire from_byte2;
            wire from_byte3;
            if (byte_g < BLOCK_SIZE) begin : gen_byte0
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = byte_g;
                assign from_byte0 = miss_mask[0] && (miss_addr[OFFSET_WIDTH-1:0] == BYTE_OFFSET);
            end
            if (byte_g >= 1 && byte_g < BLOCK_SIZE) begin : gen_byte1
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = byte_g - 1;
                assign from_byte1 = miss_mask[1] && (miss_addr[OFFSET_WIDTH-1:0] == BYTE_OFFSET);
            end else begin : gen_no_byte1
                assign from_byte1 = 1'b0;
            end
            if (byte_g >= 2 && byte_g < BLOCK_SIZE) begin : gen_byte2
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = byte_g - 2;
                assign from_byte2 = miss_mask[2] && (miss_addr[OFFSET_WIDTH-1:0] == BYTE_OFFSET);
            end else begin : gen_no_byte2
                assign from_byte2 = 1'b0;
            end
            if (byte_g >= 3 && byte_g < BLOCK_SIZE) begin : gen_byte3
                localparam [OFFSET_WIDTH-1:0] BYTE_OFFSET = byte_g - 3;
                assign from_byte3 = miss_mask[3] && (miss_addr[OFFSET_WIDTH-1:0] == BYTE_OFFSET);
            end else begin : gen_no_byte3
                assign from_byte3 = 1'b0;
            end
            assign store_miss_be[byte_g] = from_byte0 | from_byte1 | from_byte2 | from_byte3;
        end
    endgenerate

    // One SRAM entry holds all the ways of a set. A refill or a hit can
    // update multiple ages within that entry on the same clock edge.
    wire [SETIND_WIDTH-1:0] miss_set =
        NUM_SETS > 1 ? miss_addr[OFFSET_WIDTH +: SETIND_WIDTH] : 1'b0;
    wire refill = (state == WAIT_MEM) && i_mem_valid;
    wire touch = (state == IDLE) && (i_ren || i_wen) && hit;
    wire [SRAM_META_W-1:0] request_meta =
        i_sram_meta[i_addr_setind*SRAM_META_W +: SRAM_META_W];
    wire [SRAM_META_W-1:0] write_meta =
        i_sram_meta[o_sram_meta_waddr*SRAM_META_W +: SRAM_META_W];

    assign o_sram_meta_we = !i_rst && (refill || touch);
    assign o_sram_meta_waddr = refill ? miss_set : i_addr_setind;

    generate
        for (way_g = 0; way_g < NUM_WAYS; way_g = way_g + 1) begin : gen_metadata
            localparam [WAY_WIDTH-1:0] WAY_NUMBER = way_g;
            wire [TAG_WIDTH-1:0] old_tag;
            wire old_valid, old_dirty;
            wire [WAY_WIDTH-1:0] old_age;
            wire [WAY_WIDTH-1:0] new_age;
            wire replace_way = refill && (WAY_NUMBER == miss_way);
            wire hit_this_way = touch && (WAY_NUMBER == hit_way);
            wire age_increases = (refill && old_valid) ||
                                 (touch && (old_age < lru_age[hit_way]));

            assign {tag[way_g], valid[way_g], dirty[way_g], lru_age[way_g]} =
                request_meta[way_g*WAY_META_W +: WAY_META_W];
            assign {old_tag, old_valid, old_dirty, old_age} =
                write_meta[way_g*WAY_META_W +: WAY_META_W];
            assign new_age = (replace_way || hit_this_way) ? {WAY_WIDTH{1'b0}} :
                             age_increases ? old_age + 1'b1 : old_age;
            assign o_sram_meta_wdata[way_g*WAY_META_W +: WAY_META_W] = {
                replace_way ? miss_addr[31 -: TAG_WIDTH] : old_tag,
                replace_way ? 1'b1 : old_valid,
                replace_way ? 1'b0 : old_dirty,
                new_age
            };
        end
    endgenerate

    // Main request controller: memory handshakes and miss registers only.
    assign o_stall = (state != IDLE) ||
                     ((state == IDLE) && !store_completed && (i_ren || i_wen) && !hit);
    assign o_store_miss = (state == STORE_MISS);
    assign o_mem_rd = (state == READ_REQ);
    assign o_mem_rd_addr = {miss_addr[31:OFFSET_WIDTH], {OFFSET_WIDTH{1'b0}}};
    assign o_mem_wr = (state == WRITEBACK) || (state == STORE_MISS);
    wire [LINE_ADDR_WIDTH-1:0] victim_line = (victim_tag << SET_BITS) | miss_set;
    assign o_mem_wr_addr = (state == WRITEBACK) ?
        {victim_line, {OFFSET_WIDTH{1'b0}}} : o_mem_rd_addr;
    assign o_mem_wr_be = (state == WRITEBACK) ? {BLOCK_SIZE{1'b1}} :
                         (state == STORE_MISS) ? store_miss_be : {BLOCK_SIZE{1'b0}};
    assign o_refill = refill;
    // A write miss is write-allocate: install the fetched line, then update
    // the selected word while issuing the write-through transaction.
    assign o_update = ((state == IDLE) && i_wen && hit) || (state == STORE_MISS);
    assign o_way = (state == IDLE) ? (hit ? hit_way : victim_way) : miss_way;
    assign o_store_mask = miss_mask;
    assign o_store_data = miss_wdata;
    assign o_store_offset = miss_addr[OFFSET_WIDTH-1:0];
    assign o_data_setind = (state == IDLE) ? i_addr_setind :
                           miss_set;
    assign o_data_offset = (state == IDLE) ? i_addr_offset : miss_addr[OFFSET_WIDTH-1:0];

    always @(posedge i_clk) begin
        if (i_rst) begin
            state <= IDLE;
            miss_addr <= 32'b0;
            miss_mask <= 4'b0;
            miss_wdata <= 32'b0;
            miss_is_store <= 1'b0;
            miss_way <= {WAY_WIDTH{1'b0}};
            victim_tag <= {TAG_WIDTH{1'b0}};
            store_completed <= 1'b0;
        end else begin
            if (store_completed)
                store_completed <= 1'b0;

            case (state)
                IDLE: begin
                    if (!store_completed && (i_ren || i_wen) && !hit) begin
                        miss_addr <= i_addr;
                        miss_mask <= i_mask;
                        miss_wdata <= i_wdata;
                        miss_is_store <= i_wen;
                        miss_way <= victim_way;
                        victim_tag <= tag[victim_way];
                        state <= (valid[victim_way] &&
                                  dirty[victim_way]) ? WRITEBACK : READ_REQ;
                    end
                end
                WRITEBACK: state <= READ_REQ;
                READ_REQ: state <= WAIT_MEM;
                WAIT_MEM: if (i_mem_valid)
                    state <= miss_is_store ? STORE_MISS : IDLE;
                STORE_MISS: state <= STORE_DONE;
                STORE_DONE: begin
                    store_completed <= 1'b1;
                    state <= IDLE;
                end
                default: state <= IDLE;
            endcase
        end
    end
endmodule

`default_nettype wire
