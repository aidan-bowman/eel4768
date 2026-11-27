`timescale 1ns/1ps
module rob_tb;
    reg  i_clk;
    reg  i_rst;
    reg  i_issue;
    reg  i_issue_done;
    reg [31:0] i_issue_pc;
    reg [31:0] i_issue_inst;
    reg [4:0] i_issue_rd;
    reg  i_issue_rd_wen;
    reg  i_issue_frd_wen;
    reg [4:0] i_issue_frd;
    reg [31:0] i_issue_rs1;
    reg [31:0] i_issue_rs2;
    reg  i_issue_rs1_wait;
    reg [2:0] i_issue_rs1_tag;
    reg  i_issue_rs2_wait;
    reg [2:0] i_issue_rs2_tag;
    reg [4:0] i_issue_rs1_addr;
    reg [4:0] i_issue_rs2_addr;
    reg [4:0] i_issue_frs1_addr;
    reg [4:0] i_issue_frs2_addr;
    reg [4:0] i_issue_frs3_addr;
    reg [31:0] i_issue_frs1;
    reg [31:0] i_issue_frs2;
    reg [31:0] i_issue_frs3;
    reg  i_issue_frs1_wait;
    reg [2:0] i_issue_frs1_tag;
    reg  i_issue_frs2_wait;
    reg [2:0] i_issue_frs2_tag;
    reg  i_issue_frs3_wait;
    reg [2:0] i_issue_frs3_tag;
    reg  i_issue_trap;
    reg  i_issue_halt;
    reg [31:0] i_issue_next_pc;
    reg [31:0] i_issue_mem_addr;
    reg [3:0] i_issue_mem_mask;
    reg  i_issue_mem_ren;
    reg  i_issue_mem_wen;
    reg [31:0] i_issue_mem_wdata;
    reg  i_complete;
    reg [2:0] i_complete_tag;
    reg [31:0] i_complete_value;
    reg  i_complete_trap;
    reg [4:0] i_complete_fflags;
    reg  i_complete_fcsr_write;
    reg [7:0] i_complete_fcsr_value;
    reg  i_branch_resolve;
    reg [2:0] i_branch_tag;
    reg [31:0] i_branch_next_pc;
    wire  o_full;
    wire  o_empty;
    wire [2:0] o_issue_tag;
    wire  o_head_valid;
    wire  o_head_done;
    wire [2:0] o_head_tag;
    wire [31:0] o_head_pc;
    wire [31:0] o_head_inst;
    wire [4:0] o_head_rd;
    wire  o_head_rd_wen;
    wire [31:0] o_head_value;
    wire  o_head_frd_wen;
    wire [4:0] o_head_fflags;
    wire  o_head_fcsr_write;
    wire [7:0] o_head_fcsr_value;
    wire [4:0] o_head_frd;
    wire [4:0] o_head_frs1_addr;
    wire [4:0] o_head_frs2_addr;
    wire [4:0] o_head_frs3_addr;
    wire [31:0] o_head_frs1;
    wire [31:0] o_head_frs2;
    wire [31:0] o_head_frs3;
    wire [31:0] o_head_rs1;
    wire [31:0] o_head_rs2;
    wire [4:0] o_head_rs1_addr;
    wire [4:0] o_head_rs2_addr;
    wire  o_head_trap;
    wire  o_head_halt;
    wire [31:0] o_head_next_pc;
    wire [31:0] o_head_mem_addr;
    wire [3:0] o_head_mem_mask;
    wire  o_head_mem_ren;
    wire  o_head_mem_wen;
    wire [31:0] o_head_mem_rdata;
    wire [31:0] o_head_mem_wdata;
    reg  i_commit;
    reg [2:0] i_query_tag;
    reg [2:0] i_query_tag2;
    reg [2:0] i_query_tag3;
    reg [2:0] i_query_tag4;
    reg [2:0] i_query_tag5;
    wire  o_query_valid;
    wire  o_query_done;
    wire [31:0] o_query_value;
    wire  o_query_valid2;
    wire  o_query_done2;
    wire [31:0] o_query_value2;
    wire  o_query_valid3;
    wire  o_query_done3;
    wire [31:0] o_query_value3;
    wire  o_query_valid4;
    wire  o_query_done4;
    wire [31:0] o_query_value4;
    wire  o_query_valid5;
    wire  o_query_done5;
    wire [31:0] o_query_value5;
    rob dut (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_issue(i_issue),
        .i_issue_done(i_issue_done),
        .i_issue_pc(i_issue_pc),
        .i_issue_inst(i_issue_inst),
        .i_issue_rd(i_issue_rd),
        .i_issue_rd_wen(i_issue_rd_wen),
        .i_issue_frd_wen(i_issue_frd_wen),
        .i_issue_frd(i_issue_frd),
        .i_issue_rs1(i_issue_rs1),
        .i_issue_rs2(i_issue_rs2),
        .i_issue_rs1_wait(i_issue_rs1_wait),
        .i_issue_rs1_tag(i_issue_rs1_tag),
        .i_issue_rs2_wait(i_issue_rs2_wait),
        .i_issue_rs2_tag(i_issue_rs2_tag),
        .i_issue_rs1_addr(i_issue_rs1_addr),
        .i_issue_rs2_addr(i_issue_rs2_addr),
        .i_issue_frs1_addr(i_issue_frs1_addr),
        .i_issue_frs2_addr(i_issue_frs2_addr),
        .i_issue_frs3_addr(i_issue_frs3_addr),
        .i_issue_frs1(i_issue_frs1),
        .i_issue_frs2(i_issue_frs2),
        .i_issue_frs3(i_issue_frs3),
        .i_issue_frs1_wait(i_issue_frs1_wait),
        .i_issue_frs1_tag(i_issue_frs1_tag),
        .i_issue_frs2_wait(i_issue_frs2_wait),
        .i_issue_frs2_tag(i_issue_frs2_tag),
        .i_issue_frs3_wait(i_issue_frs3_wait),
        .i_issue_frs3_tag(i_issue_frs3_tag),
        .i_issue_trap(i_issue_trap),
        .i_issue_halt(i_issue_halt),
        .i_issue_next_pc(i_issue_next_pc),
        .i_issue_mem_addr(i_issue_mem_addr),
        .i_issue_mem_mask(i_issue_mem_mask),
        .i_issue_mem_ren(i_issue_mem_ren),
        .i_issue_mem_wen(i_issue_mem_wen),
        .i_issue_mem_wdata(i_issue_mem_wdata),
        .i_complete(i_complete),
        .i_complete_tag(i_complete_tag),
        .i_complete_value(i_complete_value),
        .i_complete_trap(i_complete_trap),
        .i_complete_fflags(i_complete_fflags),
        .i_complete_fcsr_write(i_complete_fcsr_write),
        .i_complete_fcsr_value(i_complete_fcsr_value),
        .i_branch_resolve(i_branch_resolve),
        .i_branch_tag(i_branch_tag),
        .i_branch_next_pc(i_branch_next_pc),
        .o_full(o_full),
        .o_empty(o_empty),
        .o_issue_tag(o_issue_tag),
        .o_head_valid(o_head_valid),
        .o_head_done(o_head_done),
        .o_head_tag(o_head_tag),
        .o_head_pc(o_head_pc),
        .o_head_inst(o_head_inst),
        .o_head_rd(o_head_rd),
        .o_head_rd_wen(o_head_rd_wen),
        .o_head_value(o_head_value),
        .o_head_frd_wen(o_head_frd_wen),
        .o_head_fflags(o_head_fflags),
        .o_head_fcsr_write(o_head_fcsr_write),
        .o_head_fcsr_value(o_head_fcsr_value),
        .o_head_frd(o_head_frd),
        .o_head_frs1_addr(o_head_frs1_addr),
        .o_head_frs2_addr(o_head_frs2_addr),
        .o_head_frs3_addr(o_head_frs3_addr),
        .o_head_frs1(o_head_frs1),
        .o_head_frs2(o_head_frs2),
        .o_head_frs3(o_head_frs3),
        .o_head_rs1(o_head_rs1),
        .o_head_rs2(o_head_rs2),
        .o_head_rs1_addr(o_head_rs1_addr),
        .o_head_rs2_addr(o_head_rs2_addr),
        .o_head_trap(o_head_trap),
        .o_head_halt(o_head_halt),
        .o_head_next_pc(o_head_next_pc),
        .o_head_mem_addr(o_head_mem_addr),
        .o_head_mem_mask(o_head_mem_mask),
        .o_head_mem_ren(o_head_mem_ren),
        .o_head_mem_wen(o_head_mem_wen),
        .o_head_mem_rdata(o_head_mem_rdata),
        .o_head_mem_wdata(o_head_mem_wdata),
        .i_commit(i_commit),
        .i_query_tag(i_query_tag),
        .i_query_tag2(i_query_tag2),
        .i_query_tag3(i_query_tag3),
        .i_query_tag4(i_query_tag4),
        .i_query_tag5(i_query_tag5),
        .o_query_valid(o_query_valid),
        .o_query_done(o_query_done),
        .o_query_value(o_query_value),
        .o_query_valid2(o_query_valid2),
        .o_query_done2(o_query_done2),
        .o_query_value2(o_query_value2),
        .o_query_valid3(o_query_valid3),
        .o_query_done3(o_query_done3),
        .o_query_value3(o_query_value3),
        .o_query_valid4(o_query_valid4),
        .o_query_done4(o_query_done4),
        .o_query_value4(o_query_value4),
        .o_query_valid5(o_query_valid5),
        .o_query_done5(o_query_done5),
        .o_query_value5(o_query_value5)
    );
    initial begin
        i_clk = 0;
        i_rst = 0;
        i_issue = 0;
        i_issue_done = 0;
        i_issue_pc = 0;
        i_issue_inst = 0;
        i_issue_rd = 0;
        i_issue_rd_wen = 0;
        i_issue_frd_wen = 0;
        i_issue_frd = 0;
        i_issue_rs1 = 0;
        i_issue_rs2 = 0;
        i_issue_rs1_wait = 0;
        i_issue_rs1_tag = 0;
        i_issue_rs2_wait = 0;
        i_issue_rs2_tag = 0;
        i_issue_rs1_addr = 0;
        i_issue_rs2_addr = 0;
        i_issue_frs1_addr = 0;
        i_issue_frs2_addr = 0;
        i_issue_frs3_addr = 0;
        i_issue_frs1 = 0;
        i_issue_frs2 = 0;
        i_issue_frs3 = 0;
        i_issue_frs1_wait = 0;
        i_issue_frs1_tag = 0;
        i_issue_frs2_wait = 0;
        i_issue_frs2_tag = 0;
        i_issue_frs3_wait = 0;
        i_issue_frs3_tag = 0;
        i_issue_trap = 0;
        i_issue_halt = 0;
        i_issue_next_pc = 0;
        i_issue_mem_addr = 0;
        i_issue_mem_mask = 0;
        i_issue_mem_ren = 0;
        i_issue_mem_wen = 0;
        i_issue_mem_wdata = 0;
        i_complete = 0;
        i_complete_tag = 0;
        i_complete_value = 0;
        i_complete_trap = 0;
        i_complete_fflags = 0;
        i_complete_fcsr_write = 0;
        i_complete_fcsr_value = 0;
        i_branch_resolve = 0;
        i_branch_tag = 0;
        i_branch_next_pc = 0;
        i_commit = 0;
        i_query_tag = 0;
        i_query_tag2 = 0;
        i_query_tag3 = 0;
        i_query_tag4 = 0;
        i_query_tag5 = 0;
        i_clk=0; i_rst=1; #1; i_clk=1; #1; i_clk=0; i_rst=0; #2;
        if (!o_empty || o_full) $fatal(1,"ROB reset state incorrect");
        i_issue=1; i_issue_done=1; i_issue_pc=32'h100; i_issue_inst=32'h13; i_issue_rd=5; i_issue_rd_wen=1; i_issue_next_pc=32'h104;
        #1; i_clk=1; #1; i_clk=0; #1; i_issue=0;
        if (o_empty || !o_head_valid || !o_head_done || o_head_pc!==32'h100 || o_head_rd!==5) $fatal(1,"ROB issue/head mismatch");
        i_commit=1; #1; i_clk=1; #1; i_clk=0; #1; i_commit=0; #1;
        if (!o_empty) $fatal(1,"ROB did not commit head");
        $display("rob_tb PASS"); $finish;
    end
endmodule
