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
   (x <= 1073741824) ? 30 : 31

// Cache controller with generated per-way selection and per-line metadata.
module cache_controller #(
    parameter EVICT_POLICY = 0,
    parameter NUM_WAYS = 1,
    parameter CACHE_SIZE = 16,
    parameter BLOCK_SIZE = 128,
    parameter OFFSET_WIDTH = `CLOG2(BLOCK_SIZE),
    parameter SETIND_WIDTH = `CLOG2((CACHE_SIZE*1024) / (BLOCK_SIZE*NUM_WAYS)),
    parameter TAG_WIDTH = 32 - OFFSET_WIDTH - SETIND_WIDTH,
    parameter NUM_SETS = (CACHE_SIZE*1024) / (BLOCK_SIZE*NUM_WAYS),
    parameter WAY_WIDTH = (NUM_WAYS <= 1) ? 1 : `CLOG2(NUM_WAYS),
    parameter PREFETCH_EN = 0
) (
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
    // Metadata is organized by set and way, avoiding arithmetic array indices.
    reg [TAG_WIDTH-1:0] tag [0:NUM_SETS-1][0:NUM_WAYS-1];
    reg dirty [0:NUM_SETS-1][0:NUM_WAYS-1];
    reg valid [0:NUM_SETS-1][0:NUM_WAYS-1];
    reg [WAY_WIDTH-1:0] lru_age [0:NUM_SETS-1][0:NUM_WAYS-1];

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
    reg victim_dirty;
    reg [31:0] miss_addr;
    reg [3:0] miss_mask;
    reg [31:0] miss_wdata;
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
            assign way_hit[way_g] = valid[i_addr_setind][way_g] &&
                                    (tag[i_addr_setind][way_g] == i_addr_tag);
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
                                               !valid[i_addr_setind][victim_g];
            assign invalid_way_chain[victim_g+1] =
                (!invalid_seen[victim_g] && !valid[i_addr_setind][victim_g]) ?
                WAY_NUMBER : invalid_way_chain[victim_g];
            if (victim_g == 0) begin : gen_first_age
                assign max_age_chain[victim_g+1] = lru_age[i_addr_setind][victim_g];
                assign max_age_way_chain[victim_g+1] = WAY_NUMBER;
            end else begin : gen_next_age
                assign max_age_chain[victim_g+1] =
                    (lru_age[i_addr_setind][victim_g] >= max_age_chain[victim_g]) ?
                    lru_age[i_addr_setind][victim_g] : max_age_chain[victim_g];
                assign max_age_way_chain[victim_g+1] =
                    (lru_age[i_addr_setind][victim_g] >= max_age_chain[victim_g]) ?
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

    // Each generated metadata cell owns its reset, dirty-bit update and LRU update.
    genvar set_g;
    generate
        for (set_g = 0; set_g < NUM_SETS; set_g = set_g + 1) begin : gen_set
            for (way_g = 0; way_g < NUM_WAYS; way_g = way_g + 1) begin : gen_metadata
                localparam [SETIND_WIDTH-1:0] SET_NUMBER = set_g;
                localparam [WAY_WIDTH-1:0] WAY_NUMBER = way_g;
                always @(posedge i_clk) begin
                    if (i_rst) begin
                        tag[set_g][way_g] <= {TAG_WIDTH{1'b0}};
                        valid[set_g][way_g] <= 1'b0;
                        dirty[set_g][way_g] <= 1'b0;
                        lru_age[set_g][way_g] <= {WAY_WIDTH{1'b0}};
                    end else begin
                        if ((state == IDLE) && i_wen && hit &&
                            (i_addr_setind == SET_NUMBER) && (hit_way == WAY_NUMBER))
                            dirty[set_g][way_g] <= 1'b1;

                        if ((state == IDLE) && (i_ren || i_wen) && hit &&
                            (i_addr_setind == SET_NUMBER)) begin
                            if (WAY_NUMBER == hit_way)
                                lru_age[set_g][way_g] <= {WAY_WIDTH{1'b0}};
                            else if (lru_age[set_g][way_g] < lru_age[set_g][hit_way])
                                lru_age[set_g][way_g] <= lru_age[set_g][way_g] + 1'b1;
                        end

                        if ((state == WAIT_MEM) && i_mem_valid &&
                            (miss_addr[OFFSET_WIDTH +: SETIND_WIDTH] == SET_NUMBER)) begin
                            if (WAY_NUMBER == miss_way) begin
                                tag[set_g][way_g] <= miss_addr[31:OFFSET_WIDTH+SETIND_WIDTH];
                                valid[set_g][way_g] <= 1'b1;
                                dirty[set_g][way_g] <= 1'b0;
                                lru_age[set_g][way_g] <= {WAY_WIDTH{1'b0}};
                            end else if (valid[set_g][way_g]) begin
                                lru_age[set_g][way_g] <= lru_age[set_g][way_g] + 1'b1;
                            end
                        end
                    end
                end
            end
        end
    endgenerate

    // Main request controller: memory handshakes and miss registers only.
    assign o_stall = (state != IDLE) ||
                     ((state == IDLE) && !store_completed && (i_ren || i_wen) && !hit);
    assign o_store_miss = (state == STORE_MISS);
    assign o_mem_rd = (state == READ_REQ);
    assign o_mem_rd_addr = {miss_addr[31:OFFSET_WIDTH], {OFFSET_WIDTH{1'b0}}};
    assign o_mem_wr = (state == WRITEBACK) || (state == STORE_MISS);
    assign o_mem_wr_addr = (state == WRITEBACK) ?
        {victim_tag, miss_addr[OFFSET_WIDTH+SETIND_WIDTH-1:OFFSET_WIDTH], {OFFSET_WIDTH{1'b0}}} :
        {miss_addr[31:OFFSET_WIDTH], {OFFSET_WIDTH{1'b0}}};
    assign o_mem_wr_be = (state == WRITEBACK) ? {BLOCK_SIZE{1'b1}} :
                         (state == STORE_MISS) ? store_miss_be : {BLOCK_SIZE{1'b0}};
    assign o_refill = (state == WAIT_MEM) && i_mem_valid;
    assign o_update = (state == IDLE) && i_wen && hit;
    assign o_way = (state == IDLE) ? (hit ? hit_way : victim_way) : miss_way;
    assign o_store_mask = miss_mask;
    assign o_store_data = miss_wdata;
    assign o_store_offset = miss_addr[OFFSET_WIDTH-1:0];
    assign o_data_setind = (state == IDLE) ? i_addr_setind :
                           miss_addr[OFFSET_WIDTH +: SETIND_WIDTH];
    assign o_data_offset = (state == IDLE) ? i_addr_offset : miss_addr[OFFSET_WIDTH-1:0];

    always @(posedge i_clk) begin
        if (i_rst) begin
            state <= IDLE;
            miss_addr <= 32'b0;
            miss_mask <= 4'b0;
            miss_wdata <= 32'b0;
            miss_way <= {WAY_WIDTH{1'b0}};
            victim_tag <= {TAG_WIDTH{1'b0}};
            victim_dirty <= 1'b0;
            store_completed <= 1'b0;
        end else begin
            if (store_completed)
                store_completed <= 1'b0;

            case (state)
                IDLE: begin
                    if (!store_completed && (i_ren || i_wen) && !hit) begin
                        miss_addr <= {i_addr_tag, i_addr_setind, i_addr_offset};
                        miss_mask <= i_mask;
                        miss_wdata <= i_wdata;
                        if (i_wen) begin
                            state <= STORE_MISS;
                        end else begin
                            miss_way <= victim_way;
                            victim_tag <= tag[i_addr_setind][victim_way];
                            victim_dirty <= valid[i_addr_setind][victim_way] &&
                                            dirty[i_addr_setind][victim_way];
                            state <= (valid[i_addr_setind][victim_way] &&
                                      dirty[i_addr_setind][victim_way]) ? WRITEBACK : READ_REQ;
                        end
                    end
                end
                WRITEBACK: state <= READ_REQ;
                READ_REQ: state <= WAIT_MEM;
                WAIT_MEM: if (i_mem_valid) state <= IDLE;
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
`undef CLOG2
