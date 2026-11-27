`timescale 1ns/1ps
module ooo_core_tb;
    reg  i_clk;
    reg  i_rst;
    reg  i_valid;
    reg [31:0] i_pc;
    reg [31:0] i_inst;
    reg [4:0] i_rs1;
    reg [4:0] i_rs2;
    reg [31:0] i_rs1_value;
    reg [31:0] i_rs2_value;
    reg [31:0] i_frs1_value;
    reg [31:0] i_frs2_value;
    reg [31:0] i_frs3_value;
    reg [4:0] i_frs1;
    reg [4:0] i_frs2;
    reg [4:0] i_frs3;
    reg  i_frs1_en;
    reg  i_frs2_en;
    reg  i_frs3_en;
    reg  i_fpu;
    reg  i_frd_en;
    reg [4:0] i_frd;
    reg [31:0] i_imm;
    reg [4:0] i_rd;
    reg [2:0] i_alu_opsel;
    reg  i_alu_sub;
    reg  i_alu_unsigned;
    reg  i_alu_arith;
    reg  i_mext;
    reg  i_op1_pc_sel;
    reg  i_op2_imm_sel;
    reg  i_branch;
    reg  i_branch_equal;
    reg  i_branch_unsigned;
    reg  i_branch_invert;
    reg  i_jump;
    reg  i_pc_alu_sel;
    reg  i_memread;
    reg  i_memwrite;
    reg [1:0] i_memalign;
    reg  i_memb;
    reg  i_memh;
    reg  i_memw;
    reg  i_memu;
    reg  i_legal;
    reg  i_halt;
    reg  i_nop;
    wire  o_stall;
    wire  o_redirect;
    wire [31:0] o_redirect_pc;
    wire  o_rd_wen;
    wire [4:0] o_rd_waddr;
    wire [31:0] o_rd_wdata;
    wire  o_frd_wen;
    wire [4:0] o_frd_waddr;
    wire [31:0] o_frd_wdata;
    wire  o_retire_valid;
    wire [31:0] o_retire_pc;
    wire [31:0] o_retire_inst;
    wire  o_retire_trap;
    wire  o_retire_halt;
    wire [4:0] o_retire_rs1_addr;
    wire [4:0] o_retire_rs2_addr;
    wire [31:0] o_retire_rs1_data;
    wire [31:0] o_retire_rs2_data;
    wire [4:0] o_retire_rd;
    wire [31:0] o_retire_value;
    wire [31:0] o_retire_next_pc;
    wire [31:0] o_retire_mem_addr;
    wire [3:0] o_retire_mem_mask;
    wire  o_retire_mem_ren;
    wire  o_retire_mem_wen;
    wire [31:0] o_retire_mem_rdata;
    wire [31:0] o_retire_mem_wdata;
    wire [4:0] o_retire_frs1_addr;
    wire [31:0] o_retire_frs1_data;
    wire [4:0] o_retire_frs2_addr;
    wire [31:0] o_retire_frs2_data;
    wire [4:0] o_retire_frs3_addr;
    wire [31:0] o_retire_frs3_data;
    wire  o_retire_frd_wen;
    wire [4:0] o_retire_frd;
    wire [31:0] o_retire_frd_value;
    wire [4:0] o_retire_fflags;
    reg  i_cache_stall;
    reg [31:0] i_cache_rdata;
    wire  o_cache_ren;
    wire  o_cache_wen;
    wire [31:0] o_cache_addr;
    wire [3:0] o_cache_mask;
    wire [31:0] o_cache_wdata;
    wire  o_complete_valid;
    wire [2:0] o_complete_tag;
    wire [4:0] o_complete_rd;
    wire [31:0] o_complete_value;
    wire [31:0] o_complete_pc;
    ooo_core dut (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_valid(i_valid),
        .i_pc(i_pc),
        .i_inst(i_inst),
        .i_rs1(i_rs1),
        .i_rs2(i_rs2),
        .i_rs1_value(i_rs1_value),
        .i_rs2_value(i_rs2_value),
        .i_frs1_value(i_frs1_value),
        .i_frs2_value(i_frs2_value),
        .i_frs3_value(i_frs3_value),
        .i_frs1(i_frs1),
        .i_frs2(i_frs2),
        .i_frs3(i_frs3),
        .i_frs1_en(i_frs1_en),
        .i_frs2_en(i_frs2_en),
        .i_frs3_en(i_frs3_en),
        .i_fpu(i_fpu),
        .i_frd_en(i_frd_en),
        .i_frd(i_frd),
        .i_imm(i_imm),
        .i_rd(i_rd),
        .i_alu_opsel(i_alu_opsel),
        .i_alu_sub(i_alu_sub),
        .i_alu_unsigned(i_alu_unsigned),
        .i_alu_arith(i_alu_arith),
        .i_mext(i_mext),
        .i_op1_pc_sel(i_op1_pc_sel),
        .i_op2_imm_sel(i_op2_imm_sel),
        .i_branch(i_branch),
        .i_branch_equal(i_branch_equal),
        .i_branch_unsigned(i_branch_unsigned),
        .i_branch_invert(i_branch_invert),
        .i_jump(i_jump),
        .i_pc_alu_sel(i_pc_alu_sel),
        .i_memread(i_memread),
        .i_memwrite(i_memwrite),
        .i_memalign(i_memalign),
        .i_memb(i_memb),
        .i_memh(i_memh),
        .i_memw(i_memw),
        .i_memu(i_memu),
        .i_legal(i_legal),
        .i_halt(i_halt),
        .i_nop(i_nop),
        .o_stall(o_stall),
        .o_redirect(o_redirect),
        .o_redirect_pc(o_redirect_pc),
        .o_rd_wen(o_rd_wen),
        .o_rd_waddr(o_rd_waddr),
        .o_rd_wdata(o_rd_wdata),
        .o_frd_wen(o_frd_wen),
        .o_frd_waddr(o_frd_waddr),
        .o_frd_wdata(o_frd_wdata),
        .o_retire_valid(o_retire_valid),
        .o_retire_pc(o_retire_pc),
        .o_retire_inst(o_retire_inst),
        .o_retire_trap(o_retire_trap),
        .o_retire_halt(o_retire_halt),
        .o_retire_rs1_addr(o_retire_rs1_addr),
        .o_retire_rs2_addr(o_retire_rs2_addr),
        .o_retire_rs1_data(o_retire_rs1_data),
        .o_retire_rs2_data(o_retire_rs2_data),
        .o_retire_rd(o_retire_rd),
        .o_retire_value(o_retire_value),
        .o_retire_next_pc(o_retire_next_pc),
        .o_retire_mem_addr(o_retire_mem_addr),
        .o_retire_mem_mask(o_retire_mem_mask),
        .o_retire_mem_ren(o_retire_mem_ren),
        .o_retire_mem_wen(o_retire_mem_wen),
        .o_retire_mem_rdata(o_retire_mem_rdata),
        .o_retire_mem_wdata(o_retire_mem_wdata),
        .o_retire_frs1_addr(o_retire_frs1_addr),
        .o_retire_frs1_data(o_retire_frs1_data),
        .o_retire_frs2_addr(o_retire_frs2_addr),
        .o_retire_frs2_data(o_retire_frs2_data),
        .o_retire_frs3_addr(o_retire_frs3_addr),
        .o_retire_frs3_data(o_retire_frs3_data),
        .o_retire_frd_wen(o_retire_frd_wen),
        .o_retire_frd(o_retire_frd),
        .o_retire_frd_value(o_retire_frd_value),
        .o_retire_fflags(o_retire_fflags),
        .i_cache_stall(i_cache_stall),
        .i_cache_rdata(i_cache_rdata),
        .o_cache_ren(o_cache_ren),
        .o_cache_wen(o_cache_wen),
        .o_cache_addr(o_cache_addr),
        .o_cache_mask(o_cache_mask),
        .o_cache_wdata(o_cache_wdata),
        .o_complete_valid(o_complete_valid),
        .o_complete_tag(o_complete_tag),
        .o_complete_rd(o_complete_rd),
        .o_complete_value(o_complete_value),
        .o_complete_pc(o_complete_pc)
    );
    initial begin
        i_clk = 0;
        i_rst = 0;
        i_valid = 0;
        i_pc = 0;
        i_inst = 0;
        i_rs1 = 0;
        i_rs2 = 0;
        i_rs1_value = 0;
        i_rs2_value = 0;
        i_frs1_value = 0;
        i_frs2_value = 0;
        i_frs3_value = 0;
        i_frs1 = 0;
        i_frs2 = 0;
        i_frs3 = 0;
        i_frs1_en = 0;
        i_frs2_en = 0;
        i_frs3_en = 0;
        i_fpu = 0;
        i_frd_en = 0;
        i_frd = 0;
        i_imm = 0;
        i_rd = 0;
        i_alu_opsel = 0;
        i_alu_sub = 0;
        i_alu_unsigned = 0;
        i_alu_arith = 0;
        i_mext = 0;
        i_op1_pc_sel = 0;
        i_op2_imm_sel = 0;
        i_branch = 0;
        i_branch_equal = 0;
        i_branch_unsigned = 0;
        i_branch_invert = 0;
        i_jump = 0;
        i_pc_alu_sel = 0;
        i_memread = 0;
        i_memwrite = 0;
        i_memalign = 0;
        i_memb = 0;
        i_memh = 0;
        i_memw = 0;
        i_memu = 0;
        i_legal = 0;
        i_halt = 0;
        i_nop = 0;
        i_cache_stall = 0;
        i_cache_rdata = 0;
        i_clk=0; i_rst=1; #1; i_clk=1; #1; i_clk=0; i_rst=0; #2;
        #1; if (o_stall || o_retire_valid || o_complete_valid) $fatal(1,"unexpected activity while idle");
        $display("ooo_core_tb PASS"); $finish;
    end
endmodule
