`timescale 1ns/1ps
module rs_tb;
    reg  i_clk;
    reg  i_rst;
    reg  i_issue;
    wire  o_full;
    reg [2:0] i_issue_tag;
    reg [2:0] i_issue_op;
    reg [31:0] i_issue_pc;
    reg [31:0] i_issue_inst;
    reg [31:0] i_issue_a;
    reg [31:0] i_issue_b;
    reg  i_issue_a_wait;
    reg [2:0] i_issue_a_tag;
    reg  i_issue_b_wait;
    reg [2:0] i_issue_b_tag;
    reg [31:0] i_issue_c;
    reg  i_issue_c_wait;
    reg [2:0] i_issue_c_tag;
    reg [31:0] i_issue_d;
    reg  i_issue_d_wait;
    reg [2:0] i_issue_d_tag;
    reg  i_cdb_valid;
    reg [2:0] i_cdb_tag;
    reg [31:0] i_cdb_value;
    reg [2:0] i_rob_head;
    reg  i_dispatch;
    wire  o_ready;
    wire [2:0] o_tag;
    wire [2:0] o_op;
    wire [31:0] o_pc;
    wire [31:0] o_inst;
    wire [31:0] o_a;
    wire [31:0] o_b;
    wire [31:0] o_c;
    wire [31:0] o_d;
    rs dut (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_issue(i_issue),
        .o_full(o_full),
        .i_issue_tag(i_issue_tag),
        .i_issue_op(i_issue_op),
        .i_issue_pc(i_issue_pc),
        .i_issue_inst(i_issue_inst),
        .i_issue_a(i_issue_a),
        .i_issue_b(i_issue_b),
        .i_issue_a_wait(i_issue_a_wait),
        .i_issue_a_tag(i_issue_a_tag),
        .i_issue_b_wait(i_issue_b_wait),
        .i_issue_b_tag(i_issue_b_tag),
        .i_issue_c(i_issue_c),
        .i_issue_c_wait(i_issue_c_wait),
        .i_issue_c_tag(i_issue_c_tag),
        .i_issue_d(i_issue_d),
        .i_issue_d_wait(i_issue_d_wait),
        .i_issue_d_tag(i_issue_d_tag),
        .i_cdb_valid(i_cdb_valid),
        .i_cdb_tag(i_cdb_tag),
        .i_cdb_value(i_cdb_value),
        .i_rob_head(i_rob_head),
        .i_dispatch(i_dispatch),
        .o_ready(o_ready),
        .o_tag(o_tag),
        .o_op(o_op),
        .o_pc(o_pc),
        .o_inst(o_inst),
        .o_a(o_a),
        .o_b(o_b),
        .o_c(o_c),
        .o_d(o_d)
    );
    initial begin
        i_clk = 0;
        i_rst = 0;
        i_issue = 0;
        i_issue_tag = 0;
        i_issue_op = 0;
        i_issue_pc = 0;
        i_issue_inst = 0;
        i_issue_a = 0;
        i_issue_b = 0;
        i_issue_a_wait = 0;
        i_issue_a_tag = 0;
        i_issue_b_wait = 0;
        i_issue_b_tag = 0;
        i_issue_c = 0;
        i_issue_c_wait = 0;
        i_issue_c_tag = 0;
        i_issue_d = 0;
        i_issue_d_wait = 0;
        i_issue_d_tag = 0;
        i_cdb_valid = 0;
        i_cdb_tag = 0;
        i_cdb_value = 0;
        i_rob_head = 0;
        i_dispatch = 0;
        i_clk=0; i_rst=1; #1; i_clk=1; #1; i_clk=0; i_rst=0; #2;
        i_issue=1; i_issue_tag=2; i_issue_op=1; i_issue_pc=32'h100; i_issue_inst=32'h1234;
        i_issue_a=7; i_issue_b=9; #1; i_clk=1; #1; i_clk=0; #1; i_issue=0;
        if (!o_ready || o_tag!==2 || o_a!==7 || o_b!==9) $fatal(1,"RS failed to present ready entry");
        i_dispatch=1; #1; i_clk=1; #1; i_clk=0; #1; i_dispatch=0; #1;
        if (o_ready) $fatal(1,"RS did not dispatch entry");
        $display("rs_tb PASS"); $finish;
    end
endmodule
