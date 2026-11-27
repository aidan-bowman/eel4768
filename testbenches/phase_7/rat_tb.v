`timescale 1ns/1ps
module rat_tb;
    reg  i_clk;
    reg  i_rst;
    reg  i_issue;
    reg [4:0] i_issue_rd;
    reg [2:0] i_issue_tag;
    reg  i_commit;
    reg [4:0] i_commit_rd;
    reg [2:0] i_commit_tag;
    reg [4:0] i_rs1;
    reg [4:0] i_rs2;
    reg [4:0] i_rs3;
    wire  o_rs1_renamed;
    wire [2:0] o_rs1_tag;
    wire  o_rs2_renamed;
    wire [2:0] o_rs2_tag;
    wire  o_rs3_renamed;
    wire [2:0] o_rs3_tag;
    rat dut (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_issue(i_issue),
        .i_issue_rd(i_issue_rd),
        .i_issue_tag(i_issue_tag),
        .i_commit(i_commit),
        .i_commit_rd(i_commit_rd),
        .i_commit_tag(i_commit_tag),
        .i_rs1(i_rs1),
        .i_rs2(i_rs2),
        .i_rs3(i_rs3),
        .o_rs1_renamed(o_rs1_renamed),
        .o_rs1_tag(o_rs1_tag),
        .o_rs2_renamed(o_rs2_renamed),
        .o_rs2_tag(o_rs2_tag),
        .o_rs3_renamed(o_rs3_renamed),
        .o_rs3_tag(o_rs3_tag)
    );
    initial begin
        i_clk = 0;
        i_rst = 0;
        i_issue = 0;
        i_issue_rd = 0;
        i_issue_tag = 0;
        i_commit = 0;
        i_commit_rd = 0;
        i_commit_tag = 0;
        i_rs1 = 0;
        i_rs2 = 0;
        i_rs3 = 0;
        i_clk=0; i_rst=1; #1; i_clk=1; #1; i_clk=0; i_rst=0; #2;
        i_issue=1; i_issue_rd=5; i_issue_tag=3; #2; i_clk=1; #1; i_clk=0; #1; i_issue=0; i_rs1=5; #1;
        if (!o_rs1_renamed || o_rs1_tag!==3) $fatal(1,"RAT did not record rename");
        i_commit=1; i_commit_rd=5; i_commit_tag=3; #1; i_clk=1; #1; i_clk=0; #1; i_commit=0; #1;
        if (o_rs1_renamed) $fatal(1,"RAT did not clear committed mapping");
        i_rs1=0; #1; if (o_rs1_renamed) $fatal(1,"x0 unexpectedly renamed");
        $display("rat_tb PASS"); $finish;
    end
endmodule
