`default_nettype none

module hart #(
    parameter RESET_ADDR = 32'h00400000,
    parameter BYPASS_EN = 1,
    parameter EVICT_POLICY = 0,
    parameter NUM_WAYS = 1,
    parameter CACHE_SIZE = 16,
    parameter BLOCK_SIZE = 128,
    parameter PREFETCH_EN = 0,
    parameter WRITE_ALLOCATE = 0,
    parameter SRAM_SETS = CACHE_SIZE*1024 / (BLOCK_SIZE*NUM_WAYS),
    parameter SRAM_SET_W = SRAM_SETS > 1 ? $clog2(SRAM_SETS) : 1,
    parameter SRAM_LINE_W = SRAM_SETS*NUM_WAYS > 1 ? $clog2(SRAM_SETS*NUM_WAYS) : 1,
    parameter SRAM_WAY_W = NUM_WAYS > 1 ? $clog2(NUM_WAYS) : 1,
    parameter SRAM_TAG_W = 32 - $clog2(BLOCK_SIZE) - $clog2(SRAM_SETS),
    parameter SRAM_META_W = NUM_WAYS*(SRAM_TAG_W + 2 + SRAM_WAY_W)
) (
    input wire [SRAM_SETS*NUM_WAYS*BLOCK_SIZE*8-1:0] i_sram_data,
    output wire o_sram_data_we,
    output wire [SRAM_LINE_W-1:0] o_sram_data_waddr,
    output wire [BLOCK_SIZE*8-1:0] o_sram_data_wdata,
    input wire [SRAM_SETS*SRAM_META_W-1:0] i_sram_meta,
    output wire o_sram_meta_we,
    output wire [SRAM_SET_W-1:0] o_sram_meta_waddr,
    output wire [SRAM_META_W-1:0] o_sram_meta_wdata,
    input wire i_clk, input wire i_rst,
    output wire [31:0] o_imem_raddr,
    input wire [31:0] i_imem_rdata,
    input wire i_mem_ready, input wire i_mem_valid,
    input wire [BLOCK_SIZE*8-1:0] i_mem_rd_data,
    output wire o_mem_rd, output wire o_mem_wr,
    output wire [31:0] o_mem_rd_addr, output wire [31:0] o_mem_wr_addr,
    output wire [BLOCK_SIZE*8-1:0] o_mem_wr_data,
    output wire [BLOCK_SIZE-1:0] o_mem_wr_be,
    output wire o_retire_valid,
    output wire [31:0] o_retire_inst,
    output wire o_retire_trap, output wire o_retire_halt,
    output wire [4:0] o_retire_rs1_raddr, output wire [4:0] o_retire_rs2_raddr,
    output wire [31:0] o_retire_rs1_rdata, output wire [31:0] o_retire_rs2_rdata,
    output wire [4:0] o_retire_rd_waddr, output wire [31:0] o_retire_rd_wdata,
    output wire [31:0] o_retire_dmem_addr, output wire [3:0] o_retire_dmem_mask,
    output wire o_retire_dmem_ren, output wire o_retire_dmem_wen,
    output wire [31:0] o_retire_dmem_rdata, output wire [31:0] o_retire_dmem_wdata,
    output wire [31:0] o_retire_pc, output wire [31:0] o_retire_next_pc,
    output wire o_complete_valid, output wire [2:0] o_complete_tag,
    output wire [4:0] o_complete_rd, output wire [31:0] o_complete_value,
    output wire [31:0] o_complete_pc,
    output wire [4:0] o_retire_frs1_raddr, output wire [31:0] o_retire_frs1_rdata,
    output wire [4:0] o_retire_frs2_raddr, output wire [31:0] o_retire_frs2_rdata,
    output wire [4:0] o_retire_frs3_raddr, output wire [31:0] o_retire_frs3_rdata,
    output wire o_retire_frd_wen, output wire [4:0] o_retire_frd_waddr,
    output wire [31:0] o_retire_frd_wdata, output wire [4:0] o_retire_fflags
`ifdef RISCV_FORMAL
    ,`RVFI_OUTPUTS
`endif
);
    // Pipeline wiring between fetch/decode, the OoO backend, and data cache.
    wire fetch_stall;
    wire [31:0] fetch_pc, fetch_instr;
    wire fetch_nop;
    wire redirect;
    wire [31:0] redirect_pc;
    // Fetch holds its output on stalls and injects bubbles after redirects.
    fetch #(.RESET_ADDR(RESET_ADDR)) fetch_stage (
        .i_clk(i_clk), .i_rst(i_rst), .i_stall(fetch_stall),
        .i_redirect(redirect), .i_redirect_pc(redirect_pc),
        .i_imem_rdata(i_imem_rdata), .o_imem_raddr(o_imem_raddr),
        .o_pc(fetch_pc), .o_instr(fetch_instr), .o_nop(fetch_nop)
    );

    wire d_nop;
    wire [31:0] d_pc, d_inst, d_rs1_value, d_rs2_value, d_imm;
    wire [4:0] d_rs1, d_rs2, d_rd;
    wire [2:0] d_alu_opsel;
    wire d_alu_sub, d_alu_unsigned, d_alu_arith, d_mext;
    wire d_op1_pc_sel, d_op2_imm_sel, d_branch, d_branch_equal;
    wire d_branch_unsigned, d_branch_invert, d_jump, d_pc_alu_sel;
    wire d_memread, d_memwrite, d_memb, d_memh, d_memw, d_memu;
    wire [1:0] d_memalign;
    wire [4:0] d_rd_sel;
    wire d_legal, d_halt, d_trap;
    wire [31:0] d_frs1, d_frs2, d_frs3;
    wire [4:0] d_frs1_addr, d_frs2_addr, d_frs3_addr, d_frd;
    wire d_frs1_en, d_frs2_en, d_frs3_en, d_fpu_en, d_frd_en;
    wire rf_wen;
    wire [4:0] rf_waddr;
    wire [31:0] rf_wdata;
    wire rf_frd_wen;
    wire [4:0] rf_frd_waddr;
    wire [31:0] rf_frd_wdata;
    // Decode reads architectural registers and captures the fetched instruction.
    decode #(.BYPASS_EN(BYPASS_EN)) decode_stage (
        .i_clk(i_clk), .i_rst(i_rst), .i_stall(fetch_stall), .i_flush(redirect), .o_stall(),
        .i_pc(fetch_pc), .i_instr(redirect ? 32'h00000013 : fetch_instr),
        .i_nop(fetch_nop | redirect), .i_rd_waddr(rf_wen ? rf_waddr : 5'b0), .i_rd_wdata(rf_wdata),
        .i_frd_wen(rf_frd_wen), .i_frd_waddr(rf_frd_waddr), .i_frd_wdata(rf_frd_wdata),
        .o_pc(d_pc), .o_instr(d_inst), .o_nop(d_nop),
        .o_rs1_data(d_rs1_value), .o_rs2_data(d_rs2_value), .o_rs1(d_rs1), .o_rs2(d_rs2), .o_imm(d_imm),
        .o_rd(d_rd), .o_alu_opsel(d_alu_opsel), .o_alu_sub(d_alu_sub),
        .o_alu_unsigned(d_alu_unsigned), .o_alu_arith(d_alu_arith), .o_mext(d_mext),
        .o_op1_pc_sel(d_op1_pc_sel), .o_op2_imm_sel(d_op2_imm_sel),
        .o_branch(d_branch), .o_branch_equal(d_branch_equal), .o_branch_unsigned(d_branch_unsigned),
        .o_branch_invert(d_branch_invert), .o_jump(d_jump), .o_pc_alu_sel(d_pc_alu_sel),
        .o_memread(d_memread), .o_memwrite(d_memwrite), .o_memalign(d_memalign),
        .o_memb(d_memb), .o_memh(d_memh), .o_memw(d_memw), .o_memu(d_memu),
        .o_rd_sel(d_rd_sel), .o_legal(d_legal), .o_halt(d_halt), .o_trap(d_trap),
        .o_frs1_data(d_frs1), .o_frs2_data(d_frs2), .o_frs3_data(d_frs3),
        .o_frs1(d_frs1_addr), .o_frs2(d_frs2_addr), .o_frs3(d_frs3_addr),
        .o_frs1_en(d_frs1_en), .o_frs2_en(d_frs2_en), .o_frs3_en(d_frs3_en),
        .o_fpu_en(d_fpu_en), .o_frd_en(d_frd_en), .o_frd(d_frd)
    );

    wire retire_valid, retire_trap, retire_halt;
    wire [31:0] retire_pc, retire_inst, retire_rs1, retire_rs2, retire_value, retire_next_pc;
    wire [4:0] retire_rs1_addr, retire_rs2_addr, retire_rd;
    wire [31:0] retire_mem_addr, retire_mem_rdata, retire_mem_wdata;
    wire [3:0] retire_mem_mask;
    wire retire_mem_ren, retire_mem_wen;
    wire cache_ren, cache_wen, cache_stall;
    wire [31:0] cache_addr, cache_wdata, cache_rdata;
    wire [3:0] cache_mask;
    // Backend performs execution and in-order retirement.
    ooo_core backend (
        .i_clk(i_clk), .i_rst(i_rst), .i_valid(!d_nop), .i_pc(d_pc), .i_inst(d_inst),
        .i_rs1(d_rs1), .i_rs2(d_rs2), .i_rs1_value(d_rs1_value), .i_rs2_value(d_rs2_value),
        .i_frs1_value(d_frs1), .i_frs2_value(d_frs2), .i_frs3_value(d_frs3),
        .i_frs1(d_frs1_addr), .i_frs2(d_frs2_addr), .i_frs3(d_frs3_addr),
        .i_frs1_en(d_frs1_en), .i_frs2_en(d_frs2_en), .i_frs3_en(d_frs3_en),
        .i_fpu(d_fpu_en), .i_frd_en(d_frd_en), .i_frd(d_frd),
        .i_imm(d_imm), .i_rd(d_rd), .i_alu_opsel(d_alu_opsel), .i_alu_sub(d_alu_sub),
        .i_alu_unsigned(d_alu_unsigned), .i_alu_arith(d_alu_arith), .i_mext(d_mext),
        .i_op1_pc_sel(d_op1_pc_sel), .i_op2_imm_sel(d_op2_imm_sel),
        .i_branch(d_branch), .i_branch_equal(d_branch_equal), .i_branch_unsigned(d_branch_unsigned),
        .i_branch_invert(d_branch_invert), .i_jump(d_jump), .i_pc_alu_sel(d_pc_alu_sel),
        .i_memread(d_memread), .i_memwrite(d_memwrite), .i_legal(d_legal), .i_halt(d_halt), .i_nop(d_nop),
        .i_memalign(d_memalign), .i_memb(d_memb), .i_memh(d_memh), .i_memw(d_memw), .i_memu(d_memu),
        .o_stall(fetch_stall), .o_redirect(redirect), .o_redirect_pc(redirect_pc),
        .o_rd_wen(rf_wen), .o_rd_waddr(rf_waddr), .o_rd_wdata(rf_wdata),
        .o_frd_wen(rf_frd_wen), .o_frd_waddr(rf_frd_waddr), .o_frd_wdata(rf_frd_wdata),
        .o_retire_valid(retire_valid), .o_retire_pc(retire_pc), .o_retire_inst(retire_inst),
        .o_retire_trap(retire_trap), .o_retire_halt(retire_halt),
        .o_retire_rs1_addr(retire_rs1_addr), .o_retire_rs2_addr(retire_rs2_addr),
        .o_retire_rs1_data(retire_rs1), .o_retire_rs2_data(retire_rs2),
        .o_retire_rd(retire_rd), .o_retire_value(retire_value), .o_retire_next_pc(retire_next_pc),
        .o_retire_mem_addr(retire_mem_addr), .o_retire_mem_mask(retire_mem_mask),
        .o_retire_mem_ren(retire_mem_ren), .o_retire_mem_wen(retire_mem_wen),
        .o_retire_mem_rdata(retire_mem_rdata), .o_retire_mem_wdata(retire_mem_wdata),
        .o_retire_frs1_addr(o_retire_frs1_raddr), .o_retire_frs1_data(o_retire_frs1_rdata),
        .o_retire_frs2_addr(o_retire_frs2_raddr), .o_retire_frs2_data(o_retire_frs2_rdata),
        .o_retire_frs3_addr(o_retire_frs3_raddr), .o_retire_frs3_data(o_retire_frs3_rdata),
        .o_retire_frd_wen(o_retire_frd_wen), .o_retire_frd(o_retire_frd_waddr),
        .o_retire_frd_value(o_retire_frd_wdata), .o_retire_fflags(o_retire_fflags),
        .i_cache_stall(cache_stall), .i_cache_rdata(cache_rdata),
        .o_cache_ren(cache_ren), .o_cache_wen(cache_wen), .o_cache_addr(cache_addr),
        .o_cache_mask(cache_mask), .o_cache_wdata(cache_wdata),
        .o_complete_valid(o_complete_valid), .o_complete_tag(o_complete_tag),
        .o_complete_rd(o_complete_rd), .o_complete_value(o_complete_value), .o_complete_pc(o_complete_pc)
    );

    // Data cache connects backend requests to the external memory interface.
    cache #(
        .EVICT_POLICY(EVICT_POLICY), .NUM_WAYS(NUM_WAYS), .CACHE_SIZE(CACHE_SIZE),
        .BLOCK_SIZE(BLOCK_SIZE), .PREFETCH_EN(PREFETCH_EN)
    ) data_cache (
        .i_sram_data(i_sram_data),
        .o_sram_data_we(o_sram_data_we),
        .o_sram_data_waddr(o_sram_data_waddr),
        .o_sram_data_wdata(o_sram_data_wdata),
        .i_sram_meta(i_sram_meta),
        .o_sram_meta_we(o_sram_meta_we),
        .o_sram_meta_waddr(o_sram_meta_waddr),
        .o_sram_meta_wdata(o_sram_meta_wdata),
        .i_clk(i_clk), .i_rst(i_rst), .i_ren(cache_ren), .i_wen(cache_wen),
        .i_addr(cache_addr), .i_mask(cache_mask), .i_wdata(cache_wdata),
        .o_stall(cache_stall), .o_rdata(cache_rdata),
        .o_mem_rd(o_mem_rd), .o_mem_rd_addr(o_mem_rd_addr),
        .i_mem_valid(i_mem_valid), .i_mem_rd_data(i_mem_rd_data),
        .o_mem_wr(o_mem_wr), .o_mem_wr_addr(o_mem_wr_addr),
        .o_mem_wr_data(o_mem_wr_data), .o_mem_wr_be(o_mem_wr_be)
    );

    assign o_retire_valid = retire_valid;
    assign o_retire_pc = retire_pc;
    assign o_retire_inst = retire_inst;
    assign o_retire_trap = retire_trap;
    assign o_retire_halt = retire_halt;
    assign o_retire_rs1_raddr = retire_rs1_addr;
    assign o_retire_rs2_raddr = retire_rs2_addr;
    assign o_retire_rs1_rdata = retire_rs1;
    assign o_retire_rs2_rdata = retire_rs2;
    assign o_retire_rd_waddr = retire_rd;
    assign o_retire_rd_wdata = retire_value;
    assign o_retire_next_pc = retire_next_pc;
    assign o_retire_dmem_addr = retire_mem_addr;
    assign o_retire_dmem_mask = retire_mem_mask;
    assign o_retire_dmem_ren = retire_mem_ren;
    assign o_retire_dmem_wen = retire_mem_wen;
    assign o_retire_dmem_rdata = retire_mem_rdata;
    assign o_retire_dmem_wdata = retire_mem_wdata;
endmodule

`default_nettype wire
