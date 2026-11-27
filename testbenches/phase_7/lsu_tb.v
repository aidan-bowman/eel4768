`timescale 1ns/1ps
module lsu_tb;
    reg  i_clk;
    reg  i_rst;
    reg  i_issue;
    wire  o_full;
    reg  i_load;
    reg  i_store;
    reg  i_unsigned;
    reg [1:0] i_size;
    reg [2:0] i_tag;
    reg [4:0] i_rd;
    reg [31:0] i_pc;
    reg [31:0] i_addr;
    reg [31:0] i_store_data;
    reg [3:0] i_mask;
    reg  i_misaligned;
    reg  i_cdb_valid;
    reg [2:0] i_cdb_tag;
    reg [31:0] i_cdb_value;
    wire  o_load_valid;
    wire [2:0] o_load_tag;
    wire [4:0] o_load_rd;
    wire [31:0] o_load_pc;
    wire [31:0] o_load_value;
    wire  o_store_valid;
    wire [2:0] o_store_tag;
    wire [31:0] o_store_addr;
    wire [31:0] o_store_data;
    wire [3:0] o_store_mask;
    reg  i_store_commit;
    reg  i_cache_stall;
    reg  i_load_grant;
    reg [31:0] i_cache_rdata;
    wire  o_cache_ren;
    wire  o_cache_wen;
    wire [31:0] o_cache_addr;
    wire [3:0] o_cache_mask;
    wire [31:0] o_cache_wdata;
    wire  o_misaligned_trap;
    lsu dut (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_issue(i_issue),
        .o_full(o_full),
        .i_load(i_load),
        .i_store(i_store),
        .i_unsigned(i_unsigned),
        .i_size(i_size),
        .i_tag(i_tag),
        .i_rd(i_rd),
        .i_pc(i_pc),
        .i_addr(i_addr),
        .i_store_data(i_store_data),
        .i_mask(i_mask),
        .i_misaligned(i_misaligned),
        .i_cdb_valid(i_cdb_valid),
        .i_cdb_tag(i_cdb_tag),
        .i_cdb_value(i_cdb_value),
        .o_load_valid(o_load_valid),
        .o_load_tag(o_load_tag),
        .o_load_rd(o_load_rd),
        .o_load_pc(o_load_pc),
        .o_load_value(o_load_value),
        .o_store_valid(o_store_valid),
        .o_store_tag(o_store_tag),
        .o_store_addr(o_store_addr),
        .o_store_data(o_store_data),
        .o_store_mask(o_store_mask),
        .i_store_commit(i_store_commit),
        .i_cache_stall(i_cache_stall),
        .i_load_grant(i_load_grant),
        .i_cache_rdata(i_cache_rdata),
        .o_cache_ren(o_cache_ren),
        .o_cache_wen(o_cache_wen),
        .o_cache_addr(o_cache_addr),
        .o_cache_mask(o_cache_mask),
        .o_cache_wdata(o_cache_wdata),
        .o_misaligned_trap(o_misaligned_trap)
    );
    initial begin
        i_clk = 0;
        i_rst = 0;
        i_issue = 0;
        i_load = 0;
        i_store = 0;
        i_unsigned = 0;
        i_size = 0;
        i_tag = 0;
        i_rd = 0;
        i_pc = 0;
        i_addr = 0;
        i_store_data = 0;
        i_mask = 0;
        i_misaligned = 0;
        i_cdb_valid = 0;
        i_cdb_tag = 0;
        i_cdb_value = 0;
        i_store_commit = 0;
        i_cache_stall = 0;
        i_load_grant = 0;
        i_cache_rdata = 0;
        i_clk=0; i_rst=1; #1; i_clk=1; #1; i_clk=0; i_rst=0; #2;
        i_issue=1; i_load=1; i_size=0; i_tag=3; i_rd=9; i_pc=32'h80; i_addr=32'h1001;
        #1; i_clk=1; #1; i_clk=0; #1; i_issue=0; i_cache_rdata=32'h80ff7f01; #1;
        if (!o_cache_ren || !o_load_valid || o_load_tag!==3 || o_load_rd!==9 || o_load_value!==32'hffffff7f) $fatal(1,"LSU byte load decode mismatch");
        i_load_grant=1; #1; i_clk=1; #1; i_clk=0; #1; i_load_grant=0; #1;
        if (o_load_valid || o_cache_ren) $fatal(1,"LSU did not retire granted load");
        $display("lsu_tb PASS"); $finish;
    end
endmodule
