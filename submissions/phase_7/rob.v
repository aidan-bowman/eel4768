`default_nettype none

// Eight-entry circular reorder buffer. Architectural state is written only
// through the commit outputs; completion updates an entry by its three-bit tag.
module rob (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire        i_issue,
    input  wire        i_issue_done,
    input  wire [31:0] i_issue_pc,
    input  wire [31:0] i_issue_inst,
    input  wire [4:0]  i_issue_rd,
    input  wire        i_issue_rd_wen,
    input  wire        i_issue_frd_wen,
    input  wire [4:0]  i_issue_frd,
    input  wire [31:0] i_issue_rs1,
    input  wire [31:0] i_issue_rs2,
    input  wire        i_issue_rs1_wait,
    input  wire [2:0]  i_issue_rs1_tag,
    input  wire        i_issue_rs2_wait,
    input  wire [2:0]  i_issue_rs2_tag,
    input  wire [4:0]  i_issue_rs1_addr,
    input  wire [4:0]  i_issue_rs2_addr,
    input  wire [4:0]  i_issue_frs1_addr,
    input  wire [4:0]  i_issue_frs2_addr,
    input wire [4:0] i_issue_frs3_addr,
    input  wire [31:0] i_issue_frs1,
    input  wire [31:0] i_issue_frs2,
    input  wire [31:0] i_issue_frs3,
    input  wire        i_issue_frs1_wait,
    input  wire [2:0]  i_issue_frs1_tag,
    input  wire        i_issue_frs2_wait,
    input  wire [2:0]  i_issue_frs2_tag,
    input  wire        i_issue_frs3_wait,
    input  wire [2:0]  i_issue_frs3_tag,
    input  wire        i_issue_trap,
    input  wire        i_issue_halt,
    input  wire [31:0] i_issue_next_pc,
    input  wire [31:0] i_issue_mem_addr,
    input  wire [3:0]  i_issue_mem_mask,
    input  wire        i_issue_mem_ren,
    input  wire        i_issue_mem_wen,
    input  wire [31:0] i_issue_mem_wdata,
    input  wire        i_complete,
    input  wire [2:0]  i_complete_tag,
    input  wire [31:0] i_complete_value,
    input  wire        i_complete_trap,
    input  wire [4:0]  i_complete_fflags,
    input  wire        i_complete_fcsr_write,
    input  wire [7:0]  i_complete_fcsr_value,
    input  wire        i_branch_resolve,
    input  wire [2:0]  i_branch_tag,
    input  wire [31:0] i_branch_next_pc,
    output wire        o_full,
    output wire        o_empty,
    output wire [2:0]  o_issue_tag,
    output wire        o_head_valid,
    output wire        o_head_done,
    output wire [2:0]  o_head_tag,
    output wire [31:0] o_head_pc,
    output wire [31:0] o_head_inst,
    output wire [4:0]  o_head_rd,
    output wire        o_head_rd_wen,
    output wire [31:0] o_head_value,
    output wire        o_head_frd_wen,
    output wire [4:0]  o_head_fflags,
    output wire        o_head_fcsr_write,
    output wire [7:0]  o_head_fcsr_value,
    output wire [4:0]  o_head_frd,
    output wire [4:0]  o_head_frs1_addr,
    output wire [4:0]  o_head_frs2_addr,
    output wire [4:0]  o_head_frs3_addr,
    output wire [31:0] o_head_frs1,
    output wire [31:0] o_head_frs2,
    output wire [31:0] o_head_frs3,
    output wire [31:0] o_head_rs1,
    output wire [31:0] o_head_rs2,
    output wire [4:0]  o_head_rs1_addr,
    output wire [4:0]  o_head_rs2_addr,
    output wire        o_head_trap,
    output wire        o_head_halt,
    output wire [31:0] o_head_next_pc,
    output wire [31:0] o_head_mem_addr,
    output wire [3:0]  o_head_mem_mask,
    output wire        o_head_mem_ren,
    output wire        o_head_mem_wen,
    output wire [31:0] o_head_mem_rdata,
    output wire [31:0] o_head_mem_wdata,
    input  wire        i_commit,
    input  wire [2:0]  i_query_tag,
    input  wire [2:0]  i_query_tag2,
    input  wire [2:0]  i_query_tag3,
    input  wire [2:0]  i_query_tag4,
    input  wire [2:0]  i_query_tag5,
    output wire        o_query_valid,
    output wire        o_query_done,
    output wire [31:0] o_query_value,
    output wire        o_query_valid2,
    output wire        o_query_done2,
    output wire [31:0] o_query_value2,
    output wire        o_query_valid3,
    output wire        o_query_done3,
    output wire [31:0] o_query_value3,
    output wire        o_query_valid4,
    output wire        o_query_done4,
    output wire [31:0] o_query_value4,
    output wire        o_query_valid5,
    output wire        o_query_done5,
    output wire [31:0] o_query_value5
);
    // Head and tail identify the oldest entry and next allocation slot.
    reg [2:0] head, tail;
    reg [3:0] count;
    reg [7:0] valid, done, rd_wen, frd_wen, trap, halt, fcsr_write;
    reg [4:0] fflags [0:7], frd [0:7];
    reg [7:0] fcsr_value [0:7];
    reg [31:0] pc [0:7];
    reg [31:0] inst [0:7];
    reg [4:0] rd [0:7], rs1_addr [0:7], rs2_addr [0:7];
    reg [4:0] frs1_addr [0:7], frs2_addr [0:7], frs3_addr [0:7];
    reg [31:0] value [0:7], rs1 [0:7], rs2 [0:7], next_pc [0:7];
    reg [7:0] rs1_wait, rs2_wait;
    reg [2:0] rs1_tag [0:7], rs2_tag [0:7];
    reg [31:0] frs1 [0:7], frs2 [0:7], frs3 [0:7];
    reg [7:0] frs1_wait, frs2_wait, frs3_wait;
    reg [2:0] frs1_tag [0:7], frs2_tag [0:7], frs3_tag [0:7];
    reg [31:0] mem_addr [0:7], mem_wdata [0:7];
    reg [3:0] mem_mask [0:7];
    reg [7:0] mem_ren, mem_wen;
    wire [2:0] tail_next = tail + 3'd1;
    // Expose the head entry and provide parallel tag-based operand queries.
    assign o_full = (count == 4'd8);
    assign o_empty = (count == 4'd0);
    assign o_issue_tag = tail;
    assign o_head_valid = valid[head];
    assign o_head_done = done[head];
    assign o_head_tag = head;
    assign o_head_pc = pc[head];
    assign o_head_inst = inst[head];
    assign o_head_rd = rd[head];
    assign o_head_rd_wen = rd_wen[head];
    assign o_head_value = value[head];
    assign o_head_frd_wen = frd_wen[head];
    assign o_head_frd = frd[head];
    assign o_head_fflags = fflags[head];
    assign o_head_fcsr_write = fcsr_write[head];
    assign o_head_fcsr_value = fcsr_value[head];
    assign o_head_frs1_addr = frs1_addr[head];
    assign o_head_frs2_addr = frs2_addr[head];
    assign o_head_frs3_addr = frs3_addr[head];
    assign o_head_frs1 = frs1[head];
    assign o_head_frs2 = frs2[head];
    assign o_head_frs3 = frs3[head];
    assign o_head_rs1 = rs1[head];
    assign o_head_rs2 = rs2[head];
    assign o_head_rs1_addr = rs1_addr[head];
    assign o_head_rs2_addr = rs2_addr[head];
    assign o_head_trap = trap[head];
    assign o_head_halt = halt[head];
    assign o_head_next_pc = next_pc[head];
    assign o_head_mem_addr = mem_addr[head];
    assign o_head_mem_mask = mem_mask[head];
    assign o_head_mem_ren = mem_ren[head];
    assign o_head_mem_wen = mem_wen[head];
    assign o_head_mem_rdata = mem_ren[head] ? value[head] : 32'b0;
    assign o_head_mem_wdata = mem_wdata[head];
    assign o_query_valid = valid[i_query_tag];
    assign o_query_done = done[i_query_tag];
    assign o_query_value = value[i_query_tag];
    assign o_query_valid2 = valid[i_query_tag2];
    assign o_query_done2 = done[i_query_tag2];
    assign o_query_value2 = value[i_query_tag2];
    assign o_query_valid3 = valid[i_query_tag3];
    assign o_query_done3 = done[i_query_tag3];
    assign o_query_value3 = value[i_query_tag3];
    assign o_query_valid4 = valid[i_query_tag4];
    assign o_query_done4 = done[i_query_tag4];
    assign o_query_value4 = value[i_query_tag4];
    assign o_query_valid5 = valid[i_query_tag5];
    assign o_query_done5 = done[i_query_tag5];
    assign o_query_value5 = value[i_query_tag5];

    // Issue, completion wakeups, and in-order retirement update the entries.
    always @(posedge i_clk) begin
        if (i_rst) begin
            head <= 3'b0; tail <= 3'b0; count <= 4'b0;
            valid <= 8'b0; done <= 8'b0; rd_wen <= 8'b0; frd_wen <= 8'b0;
            fcsr_write <= 8'b0;
            trap <= 8'b0; halt <= 8'b0; mem_ren <= 8'b0; mem_wen <= 8'b0;
        end else begin
            if (i_issue && !o_full) begin
                valid[tail] <= 1'b1; done[tail] <= i_issue_done;
                pc[tail] <= i_issue_pc; inst[tail] <= i_issue_inst;
                rd[tail] <= i_issue_rd; rd_wen[tail] <= i_issue_rd_wen;
                frd[tail] <= i_issue_frd; frd_wen[tail] <= i_issue_frd_wen;
                rs1[tail] <= i_issue_rs1; rs2[tail] <= i_issue_rs2;
                rs1_wait[tail] <= i_issue_rs1_wait; rs2_wait[tail] <= i_issue_rs2_wait;
                rs1_tag[tail] <= i_issue_rs1_tag; rs2_tag[tail] <= i_issue_rs2_tag;
                rs1_addr[tail] <= i_issue_rs1_addr; rs2_addr[tail] <= i_issue_rs2_addr;
                frs1_addr[tail] <= i_issue_frs1_addr; frs2_addr[tail] <= i_issue_frs2_addr;
                frs3_addr[tail] <= i_issue_frs3_addr;
                frs1[tail] <= i_issue_frs1; frs2[tail] <= i_issue_frs2; frs3[tail] <= i_issue_frs3;
                frs1_wait[tail] <= i_issue_frs1_wait; frs2_wait[tail] <= i_issue_frs2_wait;
                frs3_wait[tail] <= i_issue_frs3_wait;
                frs1_tag[tail] <= i_issue_frs1_tag; frs2_tag[tail] <= i_issue_frs2_tag;
                frs3_tag[tail] <= i_issue_frs3_tag;
                trap[tail] <= i_issue_trap; halt[tail] <= i_issue_halt;
                next_pc[tail] <= i_issue_next_pc; value[tail] <= 32'b0;
                mem_addr[tail] <= i_issue_mem_addr; mem_mask[tail] <= i_issue_mem_mask;
                mem_ren[tail] <= i_issue_mem_ren; mem_wen[tail] <= i_issue_mem_wen;
                mem_wdata[tail] <= i_issue_mem_wdata;
                tail <= tail_next;
            end
            if (i_complete && valid[i_complete_tag]) begin
                done[i_complete_tag] <= 1'b1;
                value[i_complete_tag] <= i_complete_value;
                trap[i_complete_tag] <= trap[i_complete_tag] | i_complete_trap;
                fflags[i_complete_tag] <= i_complete_fflags;
                fcsr_write[i_complete_tag] <= i_complete_fcsr_write;
                fcsr_value[i_complete_tag] <= i_complete_fcsr_value;
            end
            // Ignore completions for invalid slots during both entry updates
            // and operand wakeups; otherwise a dead tag could wake consumers.
            if (i_complete && valid[i_complete_tag]) begin
                if (valid[0] && rs1_wait[0] && (rs1_tag[0] == i_complete_tag)) begin
                    rs1[0] <= i_complete_value;
                    rs1_wait[0] <= 1'b0;
                end
                if (valid[1] && rs1_wait[1] && (rs1_tag[1] == i_complete_tag)) begin
                    rs1[1] <= i_complete_value;
                    rs1_wait[1] <= 1'b0;
                end
                if (valid[2] && rs1_wait[2] && (rs1_tag[2] == i_complete_tag)) begin
                    rs1[2] <= i_complete_value;
                    rs1_wait[2] <= 1'b0;
                end
                if (valid[3] && rs1_wait[3] && (rs1_tag[3] == i_complete_tag)) begin
                    rs1[3] <= i_complete_value;
                    rs1_wait[3] <= 1'b0;
                end
                if (valid[4] && rs1_wait[4] && (rs1_tag[4] == i_complete_tag)) begin
                    rs1[4] <= i_complete_value;
                    rs1_wait[4] <= 1'b0;
                end
                if (valid[5] && rs1_wait[5] && (rs1_tag[5] == i_complete_tag)) begin
                    rs1[5] <= i_complete_value;
                    rs1_wait[5] <= 1'b0;
                end
                if (valid[6] && rs1_wait[6] && (rs1_tag[6] == i_complete_tag)) begin
                    rs1[6] <= i_complete_value;
                    rs1_wait[6] <= 1'b0;
                end
                if (valid[7] && rs1_wait[7] && (rs1_tag[7] == i_complete_tag)) begin
                    rs1[7] <= i_complete_value;
                    rs1_wait[7] <= 1'b0;
                end
                if (valid[0] && rs2_wait[0] && (rs2_tag[0] == i_complete_tag)) begin
                    rs2[0] <= i_complete_value;
                    rs2_wait[0] <= 1'b0;
                end
                if (valid[1] && rs2_wait[1] && (rs2_tag[1] == i_complete_tag)) begin
                    rs2[1] <= i_complete_value;
                    rs2_wait[1] <= 1'b0;
                end
                if (valid[2] && rs2_wait[2] && (rs2_tag[2] == i_complete_tag)) begin
                    rs2[2] <= i_complete_value;
                    rs2_wait[2] <= 1'b0;
                end
                if (valid[3] && rs2_wait[3] && (rs2_tag[3] == i_complete_tag)) begin
                    rs2[3] <= i_complete_value;
                    rs2_wait[3] <= 1'b0;
                end
                if (valid[4] && rs2_wait[4] && (rs2_tag[4] == i_complete_tag)) begin
                    rs2[4] <= i_complete_value;
                    rs2_wait[4] <= 1'b0;
                end
                if (valid[5] && rs2_wait[5] && (rs2_tag[5] == i_complete_tag)) begin
                    rs2[5] <= i_complete_value;
                    rs2_wait[5] <= 1'b0;
                end
                if (valid[6] && rs2_wait[6] && (rs2_tag[6] == i_complete_tag)) begin
                    rs2[6] <= i_complete_value;
                    rs2_wait[6] <= 1'b0;
                end
                if (valid[7] && rs2_wait[7] && (rs2_tag[7] == i_complete_tag)) begin
                    rs2[7] <= i_complete_value;
                    rs2_wait[7] <= 1'b0;
                end
                if (valid[0] && frs1_wait[0] && (frs1_tag[0] == i_complete_tag)) begin
                    frs1[0] <= i_complete_value;
                    frs1_wait[0] <= 1'b0;
                end
                if (valid[0] && frs2_wait[0] && (frs2_tag[0] == i_complete_tag)) begin
                    frs2[0] <= i_complete_value;
                    frs2_wait[0] <= 1'b0;
                end
                if (valid[0] && frs3_wait[0] && (frs3_tag[0] == i_complete_tag)) begin
                    frs3[0] <= i_complete_value;
                    frs3_wait[0] <= 1'b0;
                end
                if (valid[1] && frs1_wait[1] && (frs1_tag[1] == i_complete_tag)) begin
                    frs1[1] <= i_complete_value;
                    frs1_wait[1] <= 1'b0;
                end
                if (valid[1] && frs2_wait[1] && (frs2_tag[1] == i_complete_tag)) begin
                    frs2[1] <= i_complete_value;
                    frs2_wait[1] <= 1'b0;
                end
                if (valid[1] && frs3_wait[1] && (frs3_tag[1] == i_complete_tag)) begin
                    frs3[1] <= i_complete_value;
                    frs3_wait[1] <= 1'b0;
                end
                if (valid[2] && frs1_wait[2] && (frs1_tag[2] == i_complete_tag)) begin
                    frs1[2] <= i_complete_value;
                    frs1_wait[2] <= 1'b0;
                end
                if (valid[2] && frs2_wait[2] && (frs2_tag[2] == i_complete_tag)) begin
                    frs2[2] <= i_complete_value;
                    frs2_wait[2] <= 1'b0;
                end
                if (valid[2] && frs3_wait[2] && (frs3_tag[2] == i_complete_tag)) begin
                    frs3[2] <= i_complete_value;
                    frs3_wait[2] <= 1'b0;
                end
                if (valid[3] && frs1_wait[3] && (frs1_tag[3] == i_complete_tag)) begin
                    frs1[3] <= i_complete_value;
                    frs1_wait[3] <= 1'b0;
                end
                if (valid[3] && frs2_wait[3] && (frs2_tag[3] == i_complete_tag)) begin
                    frs2[3] <= i_complete_value;
                    frs2_wait[3] <= 1'b0;
                end
                if (valid[3] && frs3_wait[3] && (frs3_tag[3] == i_complete_tag)) begin
                    frs3[3] <= i_complete_value;
                    frs3_wait[3] <= 1'b0;
                end
                if (valid[4] && frs1_wait[4] && (frs1_tag[4] == i_complete_tag)) begin
                    frs1[4] <= i_complete_value;
                    frs1_wait[4] <= 1'b0;
                end
                if (valid[4] && frs2_wait[4] && (frs2_tag[4] == i_complete_tag)) begin
                    frs2[4] <= i_complete_value;
                    frs2_wait[4] <= 1'b0;
                end
                if (valid[4] && frs3_wait[4] && (frs3_tag[4] == i_complete_tag)) begin
                    frs3[4] <= i_complete_value;
                    frs3_wait[4] <= 1'b0;
                end
                if (valid[5] && frs1_wait[5] && (frs1_tag[5] == i_complete_tag)) begin
                    frs1[5] <= i_complete_value;
                    frs1_wait[5] <= 1'b0;
                end
                if (valid[5] && frs2_wait[5] && (frs2_tag[5] == i_complete_tag)) begin
                    frs2[5] <= i_complete_value;
                    frs2_wait[5] <= 1'b0;
                end
                if (valid[5] && frs3_wait[5] && (frs3_tag[5] == i_complete_tag)) begin
                    frs3[5] <= i_complete_value;
                    frs3_wait[5] <= 1'b0;
                end
                if (valid[6] && frs1_wait[6] && (frs1_tag[6] == i_complete_tag)) begin
                    frs1[6] <= i_complete_value;
                    frs1_wait[6] <= 1'b0;
                end
                if (valid[6] && frs2_wait[6] && (frs2_tag[6] == i_complete_tag)) begin
                    frs2[6] <= i_complete_value;
                    frs2_wait[6] <= 1'b0;
                end
                if (valid[6] && frs3_wait[6] && (frs3_tag[6] == i_complete_tag)) begin
                    frs3[6] <= i_complete_value;
                    frs3_wait[6] <= 1'b0;
                end
                if (valid[7] && frs1_wait[7] && (frs1_tag[7] == i_complete_tag)) begin
                    frs1[7] <= i_complete_value;
                    frs1_wait[7] <= 1'b0;
                end
                if (valid[7] && frs2_wait[7] && (frs2_tag[7] == i_complete_tag)) begin
                    frs2[7] <= i_complete_value;
                    frs2_wait[7] <= 1'b0;
                end
                if (valid[7] && frs3_wait[7] && (frs3_tag[7] == i_complete_tag)) begin
                    frs3[7] <= i_complete_value;
                    frs3_wait[7] <= 1'b0;
                end
            end
            if (i_branch_resolve && valid[i_branch_tag])
                next_pc[i_branch_tag] <= i_branch_next_pc;
            if (i_commit && !o_empty && o_head_done) begin
                valid[head] <= 1'b0; done[head] <= 1'b0;
                head <= head + 3'd1;
            end
            case ({i_issue && !o_full, i_commit && !o_empty && o_head_done})
                2'b10: count <= count + 4'd1;
                2'b01: count <= count - 4'd1;
                default: count <= count;
            endcase
        end
    end
endmodule

`default_nettype wire
