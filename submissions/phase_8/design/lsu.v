`default_nettype none

// In-order eight-entry memory queue. Loads are offered to the CDB only when
// the head request completes; stores are held until their ROB head commits.
module lsu (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire        i_issue,
    output wire        o_full,
    input  wire        i_load,
    input  wire        i_store,
    input  wire        i_unsigned,
    input  wire [1:0]  i_size,
    input  wire [2:0]  i_tag,
    input  wire [4:0]  i_rd,
    input  wire [31:0] i_pc,
    input  wire [31:0] i_addr,
    input  wire [31:0] i_store_data,
    input  wire [3:0]  i_mask,
    input  wire        i_misaligned,
    input  wire        i_cdb_valid,
    input  wire [2:0]  i_cdb_tag,
    input  wire [31:0] i_cdb_value,
    output wire        o_load_valid,
    output wire [2:0]  o_load_tag,
    output wire [4:0]  o_load_rd,
    output wire [31:0] o_load_pc,
    output wire [31:0] o_load_value,
    output wire        o_store_valid,
    output wire [2:0]  o_store_tag,
    output wire [31:0] o_store_addr,
    output wire [31:0] o_store_data,
    output wire [3:0]  o_store_mask,
    input  wire        i_store_commit,
    input  wire        i_cache_stall,
    input  wire        i_load_grant,
    input  wire [31:0] i_cache_rdata,
    output wire        o_cache_ren,
    output wire        o_cache_wen,
    output wire [31:0] o_cache_addr,
    output wire [3:0]  o_cache_mask,
    output wire [31:0] o_cache_wdata,
    output wire        o_misaligned_trap
);
    // Queue each memory operation until its load completes or store commits.
    reg [7:0] valid, is_load, ready, misaligned;
    reg [7:0] unsigned_load;
    reg [1:0] size [0:7];
    reg [2:0] tag [0:7];
    reg [4:0] rd [0:7];
    reg [31:0] pc [0:7];
    reg [31:0] addr [0:7];
    reg [31:0] data [0:7];
    reg [3:0] mask [0:7];
    reg [2:0] head, tail;
    reg [3:0] count;
    wire enqueue = i_issue && !o_full;
    assign o_full = (count == 4'd8);
    assign o_store_valid = valid[head] && !is_load[head] &&
                           ready[head] && !misaligned[head];
    assign o_store_tag = tag[head];
    assign o_store_addr = addr[head];
    assign o_store_data = data[head];
    assign o_store_mask = mask[head];
    assign o_misaligned_trap = valid[head] && misaligned[head];
    assign o_cache_ren = valid[head] && is_load[head] &&
                         ready[head] && !misaligned[head];
    assign o_cache_wen = i_store_commit && o_store_valid;
    assign o_cache_addr = {addr[head][31:2], 2'b00};
    assign o_cache_mask = mask[head];
    assign o_cache_wdata = data[head];
    assign o_load_valid = valid[head] && is_load[head] && ready[head] &&
                          !misaligned[head] && !i_cache_stall;
    assign o_load_tag = tag[head];
    assign o_load_rd = rd[head];
    assign o_load_pc = pc[head];
    wire [7:0] selected_byte = addr[head][1:0] == 2'b00 ? i_cache_rdata[7:0] :
                               addr[head][1:0] == 2'b01 ? i_cache_rdata[15:8] :
                               addr[head][1:0] == 2'b10 ? i_cache_rdata[23:16] :
                                                         i_cache_rdata[31:24];
    wire [15:0] selected_half = addr[head][1] ? i_cache_rdata[31:16] : i_cache_rdata[15:0];
    wire [31:0] extended_byte = unsigned_load[head]
        ? {24'b0, selected_byte}
        : {{24{selected_byte[7]}}, selected_byte};
    wire [31:0] extended_half = unsigned_load[head]
        ? {16'b0, selected_half}
        : {{16{selected_half[15]}}, selected_half};
    assign o_load_value = size[head] == 2'b10 ? i_cache_rdata :
                          size[head] == 2'b01 ? extended_half :
                                                extended_byte;

    // Enqueue requests and remove only completed head operations.
    always @(posedge i_clk) begin
        if (i_rst) begin
            valid <= 8'b0; is_load <= 8'b0; ready <= 8'b0; unsigned_load <= 8'b0;
            misaligned <= 8'b0; head <= 3'b0; tail <= 3'b0; count <= 4'b0;
        end else begin
            if (enqueue) begin
                valid[tail] <= 1'b1;
                is_load[tail] <= i_load;
                unsigned_load[tail] <= i_unsigned;
                size[tail] <= i_size;
                ready[tail] <= 1'b1;
                misaligned[tail] <= i_misaligned;
                tag[tail] <= i_tag; rd[tail] <= i_rd; pc[tail] <= i_pc;
                addr[tail] <= i_addr; data[tail] <= i_store_data; mask[tail] <= i_mask;
                tail <= tail + 3'd1;
            end
            if ((o_load_valid && i_load_grant) || o_misaligned_trap ||
                (i_store_commit && o_store_valid && !i_cache_stall)) begin
                valid[head] <= 1'b0;
                head <= head + 3'd1;
            end
            case ({enqueue, ((o_load_valid && i_load_grant) || o_misaligned_trap ||
                             (i_store_commit && o_store_valid && !i_cache_stall))})
                2'b10: count <= count + 4'd1;
                2'b01: count <= count - 4'd1;
                default: count <= count;
            endcase
        end
    end
endmodule

`default_nettype wire
