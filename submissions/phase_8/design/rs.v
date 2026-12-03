`default_nettype none

// Parameterized reservation station. Four instances/entries can be used for
// an ALU or FP issue class; wakeups are by ROB tag on the shared CDB.
module rs #(
    parameter DEPTH = 4
) (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire        i_issue,
    output wire        o_full,
    input  wire [2:0]  i_issue_tag,
    input  wire [2:0]  i_issue_op,
    input  wire [31:0] i_issue_pc,
    input  wire [31:0] i_issue_inst,
    input  wire [31:0] i_issue_a,
    input  wire [31:0] i_issue_b,
    input  wire        i_issue_a_wait,
    input  wire [2:0]  i_issue_a_tag,
    input  wire        i_issue_b_wait,
    input  wire [2:0]  i_issue_b_tag,
    input  wire [31:0] i_issue_c,
    input  wire        i_issue_c_wait,
    input  wire [2:0]  i_issue_c_tag,
    input  wire [31:0] i_issue_d,
    input  wire        i_issue_d_wait,
    input  wire [2:0]  i_issue_d_tag,
    input  wire        i_cdb_valid,
    input  wire [2:0]  i_cdb_tag,
    input  wire [31:0] i_cdb_value,
    input  wire [2:0]  i_rob_head,
    input  wire        i_dispatch,
    output wire        o_ready,
    output wire [2:0]  o_tag,
    output wire [2:0]  o_op,
    output wire [31:0] o_pc,
    output wire [31:0] o_inst,
    output wire [31:0] o_a,
    output wire [31:0] o_b,
    output wire [31:0] o_c,
    output wire [31:0] o_d
);
    // Entries hold operands directly or retain the producer tag until wakeup.
    reg [DEPTH-1:0] valid, wait_a, wait_b, wait_c, wait_d;
    reg [2:0] tag [0:DEPTH-1], op [0:DEPTH-1];
    reg [2:0] qa [0:DEPTH-1], qb [0:DEPTH-1];
    reg [2:0] qc [0:DEPTH-1], qd [0:DEPTH-1];
    reg [31:0] pc [0:DEPTH-1], inst [0:DEPTH-1];
    reg [31:0] a [0:DEPTH-1], b [0:DEPTH-1];
    reg [31:0] c [0:DEPTH-1], d [0:DEPTH-1];
    wire [DEPTH-1:0] free_entry;
    wire [DEPTH-1:0] alloc_entry;
    // Allocate the lowest free slot and capture CDB wakeups in parallel.
    genvar g;
    generate for (g = 0; g < DEPTH; g = g + 1) begin : entries
        assign free_entry[g] = !valid[g];
        if (g == 0) begin : first_slot
            assign alloc_entry[g] = free_entry[g];
        end else begin : later_slots
            assign alloc_entry[g] = free_entry[g] && (&valid[g-1:0]);
        end
        always @(posedge i_clk) begin
            if (i_rst) begin
                valid[g] <= 1'b0;
                wait_a[g] <= 1'b0;
                wait_b[g] <= 1'b0;
                wait_c[g] <= 1'b0;
                wait_d[g] <= 1'b0;
                tag[g] <= 3'b0; op[g] <= 3'b0;
                qa[g] <= 3'b0; qb[g] <= 3'b0;
                qc[g] <= 3'b0; qd[g] <= 3'b0;
                pc[g] <= 32'b0; inst[g] <= 32'b0;
                a[g] <= 32'b0; b[g] <= 32'b0;
                c[g] <= 32'b0; d[g] <= 32'b0;
            end else begin
                if (valid[g] && i_cdb_valid && wait_a[g] && (qa[g] == i_cdb_tag)) begin
                    a[g] <= i_cdb_value; wait_a[g] <= 1'b0;
                end
                if (valid[g] && i_cdb_valid && wait_b[g] && (qb[g] == i_cdb_tag)) begin
                    b[g] <= i_cdb_value; wait_b[g] <= 1'b0;
                end
                if (valid[g] && i_cdb_valid && wait_c[g] && (qc[g] == i_cdb_tag)) begin
                    c[g] <= i_cdb_value; wait_c[g] <= 1'b0;
                end
                if (valid[g] && i_cdb_valid && wait_d[g] && (qd[g] == i_cdb_tag)) begin
                    d[g] <= i_cdb_value; wait_d[g] <= 1'b0;
                end
                if (i_issue && !o_full && alloc_entry[g]) begin
                    valid[g] <= 1'b1;
                    tag[g] <= i_issue_tag; op[g] <= i_issue_op;
                    pc[g] <= i_issue_pc; inst[g] <= i_issue_inst;
                    a[g] <= i_issue_a; b[g] <= i_issue_b;
                    c[g] <= i_issue_c; d[g] <= i_issue_d;
                    wait_a[g] <= i_issue_a_wait; wait_b[g] <= i_issue_b_wait;
                    wait_c[g] <= i_issue_c_wait; wait_d[g] <= i_issue_d_wait;
                    qa[g] <= i_issue_a_tag; qb[g] <= i_issue_b_tag;
                    qc[g] <= i_issue_c_tag; qd[g] <= i_issue_d_tag;
                end
                if (i_dispatch && valid[g] && (tag[g] == o_tag)) valid[g] <= 1'b0;
            end
        end
    end endgenerate
    assign o_full = !(|free_entry);

    // Pick the oldest ready entry by distance from the current ROB head.
    wire [DEPTH-1:0] ready;
    wire [2:0] age [0:DEPTH-1];
    generate for (g = 0; g < DEPTH; g = g + 1) begin : ready_entries
        assign age[g] = tag[g] - i_rob_head;
        assign ready[g] = valid[g] && !wait_a[g] && !wait_b[g] && !wait_c[g] && !wait_d[g];
    end endgenerate
    // Lowest modular distance wins. Fixed generate comparisons avoid procedural loops.
    wire [DEPTH-1:0] winner;
    generate for (g = 0; g < DEPTH; g = g + 1) begin : select_oldest
        if (g == 0) begin
            assign winner[g] = ready[g] &&
                ((DEPTH < 2) || !ready[1] || age[g] <= age[1]) &&
                ((DEPTH < 3) || !ready[2] || age[g] <= age[2]) &&
                ((DEPTH < 4) || !ready[3] || age[g] <= age[3]);
        end else if (g == 1) begin
            assign winner[g] = ready[g] &&
                ((DEPTH < 2) || !ready[0] || age[g] < age[0]) &&
                ((DEPTH < 3) || !ready[2] || age[g] <= age[2]) &&
                ((DEPTH < 4) || !ready[3] || age[g] <= age[3]);
        end else if (g == 2) begin
            assign winner[g] = ready[g] &&
                ((DEPTH < 3) || !ready[0] || age[g] < age[0]) &&
                ((DEPTH < 3) || !ready[1] || age[g] < age[1]) &&
                ((DEPTH < 4) || !ready[3] || age[g] <= age[3]);
        end else begin
            assign winner[g] = ready[g] &&
                ((DEPTH < 4) || !ready[0] || age[g] < age[0]) &&
                ((DEPTH < 4) || !ready[1] || age[g] < age[1]) &&
                ((DEPTH < 4) || !ready[2] || age[g] < age[2]);
        end
    end endgenerate
    assign o_ready = |winner;
    assign o_tag = winner[0] ? tag[0] : winner[1] ? tag[1] :
                   winner[2] ? tag[2] : tag[3];
    assign o_op = winner[0] ? op[0] : winner[1] ? op[1] : winner[2] ? op[2] : op[3];
    assign o_pc = winner[0] ? pc[0] : winner[1] ? pc[1] : winner[2] ? pc[2] : pc[3];
    assign o_inst = winner[0] ? inst[0] : winner[1] ? inst[1] : winner[2] ? inst[2] : inst[3];
    assign o_a = winner[0] ? a[0] : winner[1] ? a[1] : winner[2] ? a[2] : a[3];
    assign o_b = winner[0] ? b[0] : winner[1] ? b[1] : winner[2] ? b[2] : b[3];
    assign o_c = winner[0] ? c[0] : winner[1] ? c[1] : winner[2] ? c[2] : c[3];
    assign o_d = winner[0] ? d[0] : winner[1] ? d[1] : winner[2] ? d[2] : d[3];
endmodule

`default_nettype wire
