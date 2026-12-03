`default_nettype none

// Tomasulo backend for integer, floating-point, and in-order memory work.
module ooo_core (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire        i_valid,
    input  wire [31:0] i_pc,
    input  wire [31:0] i_inst,
    input  wire [4:0]  i_rs1,
    input  wire [4:0]  i_rs2,
    input  wire [31:0] i_rs1_value,
    input  wire [31:0] i_rs2_value,
    input  wire [31:0] i_frs1_value,
    input  wire [31:0] i_frs2_value,
    input  wire [31:0] i_frs3_value,
    input  wire [4:0]  i_frs1,
    input  wire [4:0]  i_frs2,
    input  wire [4:0]  i_frs3,
    input  wire        i_frs1_en,
    input  wire        i_frs2_en,
    input  wire        i_frs3_en,
    input  wire        i_fpu,
    input  wire        i_frd_en,
    input  wire [4:0]  i_frd,
    input  wire [31:0] i_imm,
    input  wire [4:0]  i_rd,
    input  wire [2:0]  i_alu_opsel,
    input  wire        i_alu_sub,
    input  wire        i_alu_unsigned,
    input  wire        i_alu_arith,
    input  wire        i_mext,
    input  wire        i_op1_pc_sel,
    input  wire        i_op2_imm_sel,
    input  wire        i_branch,
    input  wire        i_branch_equal,
    input  wire        i_branch_unsigned,
    input  wire        i_branch_invert,
    input  wire        i_jump,
    input  wire        i_pc_alu_sel,
    input  wire        i_memread,
    input  wire        i_memwrite,
    input  wire [1:0]  i_memalign,
    input  wire        i_memb,
    input  wire        i_memh,
    input  wire        i_memw,
    input  wire        i_memu,
    input  wire        i_legal,
    input  wire        i_halt,
    input  wire        i_nop,
    output wire        o_stall,
    output wire        o_redirect,
    output wire [31:0] o_redirect_pc,
    output wire        o_rd_wen,
    output wire [4:0]  o_rd_waddr,
    output wire [31:0] o_rd_wdata,
    output wire        o_frd_wen,
    output wire [4:0]  o_frd_waddr,
    output wire [31:0] o_frd_wdata,
    output wire        o_retire_valid,
    output wire [31:0] o_retire_pc,
    output wire [31:0] o_retire_inst,
    output wire        o_retire_trap,
    output wire        o_retire_halt,
    output wire [4:0]  o_retire_rs1_addr,
    output wire [4:0]  o_retire_rs2_addr,
    output wire [31:0] o_retire_rs1_data,
    output wire [31:0] o_retire_rs2_data,
    output wire [4:0]  o_retire_rd,
    output wire [31:0] o_retire_value,
    output wire [31:0] o_retire_next_pc,
    output wire [31:0] o_retire_mem_addr,
    output wire [3:0]  o_retire_mem_mask,
    output wire        o_retire_mem_ren,
    output wire        o_retire_mem_wen,
    output wire [31:0] o_retire_mem_rdata,
    output wire [31:0] o_retire_mem_wdata,
    output wire [4:0]  o_retire_frs1_addr,
    output wire [31:0] o_retire_frs1_data,
    output wire [4:0]  o_retire_frs2_addr,
    output wire [31:0] o_retire_frs2_data,
    output wire [4:0]  o_retire_frs3_addr,
    output wire [31:0] o_retire_frs3_data,
    output wire        o_retire_frd_wen,
    output wire [4:0]  o_retire_frd,
    output wire [31:0] o_retire_frd_value,
    output wire [4:0]  o_retire_fflags,
    input  wire        i_cache_stall,
    input  wire [31:0] i_cache_rdata,
    output wire        o_cache_ren,
    output wire        o_cache_wen,
    output wire [31:0] o_cache_addr,
    output wire [3:0]  o_cache_mask,
    output wire [31:0] o_cache_wdata,
    output wire        o_complete_valid,
    output wire [2:0]  o_complete_tag,
    output wire [4:0]  o_complete_rd,
    output wire [31:0] o_complete_value,
    output wire [31:0] o_complete_pc
);
    // Rename, queue, execute, and commit state shared across backend units.
    wire rat1, rat2, frat1, frat2, frat3;
    wire [2:0] rat1_tag, rat2_tag;
    wire [2:0] frat1_tag, frat2_tag, frat3_tag;
    wire rob_full, rob_empty, rob_head_valid, rob_head_done;
    wire [2:0] rob_alloc_tag, rob_head_tag;
    wire [31:0] rob_head_pc, rob_head_inst, rob_head_value;
    wire [4:0] rob_head_rd, rob_head_rs1_addr, rob_head_rs2_addr;
    wire rob_head_frd_wen, rob_head_fcsr_write;
    wire [4:0] rob_head_frd, rob_head_fflags;
    wire [7:0] rob_head_fcsr_value;
    wire [4:0] rob_head_frs1_addr, rob_head_frs2_addr, rob_head_frs3_addr;
    wire [31:0] rob_head_frs1, rob_head_frs2, rob_head_frs3;
    wire rob_head_rd_wen, rob_head_trap, rob_head_halt;
    wire [31:0] rob_head_rs1, rob_head_rs2, rob_head_next_pc;
    wire [31:0] rob_head_mem_addr, rob_head_mem_rdata, rob_head_mem_wdata;
    wire [3:0] rob_head_mem_mask;
    wire rob_head_mem_ren, rob_head_mem_wen;
    wire q1_valid, q1_done, q2_valid, q2_done;
    wire [31:0] q1_value, q2_value;
    wire qf1_valid, qf1_done, qf2_valid, qf2_done, qf3_valid, qf3_done;
    wire [31:0] qf1_value, qf2_value, qf3_value;
    wire rs_full, rs_ready;
    wire alu_dispatch;
    wire [2:0] rs_tag, rs_op;
    wire [31:0] rs_pc, rs_inst, rs_a, rs_b;
    wire [31:0] rs_c, rs_d;
    wire fp_rs_full, fp_rs_ready;
    wire [2:0] fp_rs_tag;
    wire [31:0] fp_rs_inst, fp_rs_pc, fp_rs_a, fp_rs_b, fp_rs_c, fp_rs_d;
    wire [2:0] query1 = rat1_tag;
    wire [2:0] query2 = rat2_tag;
    wire [2:0] queryf1 = frat1_tag, queryf2 = frat2_tag, queryf3 = frat3_tag;
    wire cdb_int_grant, cdb_fp0_grant, cdb_fp1_grant, cdb_load_grant;
    reg pending_valid;
    reg [2:0] pending_tag;
    reg [4:0] pending_rd;
    reg [31:0] pending_value, pending_pc;
    reg fp0_active, fp1_active, fp0_pending, fp1_pending;
    reg [2:0] fp0_tag, fp1_tag;
    reg [4:0] fp0_rd, fp1_rd;
    reg fp0_frd_wen, fp1_frd_wen, fp0_csr_write, fp1_csr_write;
    reg fp0_trap, fp1_trap;
    reg [31:0] fp0_pc, fp1_pc, fp0_inst, fp1_inst;
    reg [31:0] fp0_a, fp0_b, fp0_c, fp0_x;
    reg [31:0] fp1_a, fp1_b, fp1_c, fp1_x;
    reg [31:0] fp0_value, fp1_value;
    reg [4:0] fp0_fflags, fp1_fflags;
    reg [7:0] fp0_fcsr_data, fp1_fcsr_data;
    wire [7:0] fp0_fcsr_calc, fp1_fcsr_calc;
    reg [7:0] fcsr;
    wire [31:0] fp0_fp_result, fp0_int_result, fp1_fp_result, fp1_int_result;
    wire [4:0] fp0_flags, fp1_flags;
    wire fp0_fcsr_we, fp1_fcsr_we, fp0_rm_trap, fp1_rm_trap;
    wire fp0_busy, fp1_busy;
    wire fp0_cdb_valid = fp0_pending;
    wire fp1_cdb_valid = fp1_pending;
    wire [4:0] rob_complete_fflags = cdb_fp0_grant ? fp0_fflags : cdb_fp1_grant ? fp1_fflags : 5'b0;
    wire rob_complete_fcsr_write = (cdb_fp0_grant && fp0_csr_write) || (cdb_fp1_grant && fp1_csr_write);
    wire [7:0] rob_complete_fcsr_value = cdb_fp0_grant ? fp0_fcsr_data : fp1_fcsr_data;
    wire rob_complete_trap = (cdb_fp0_grant && fp0_trap) || (cdb_fp1_grant && fp1_trap);
    wire fp_dispatch = (fp_rs_ready && !fp0_active && !fp0_pending) ||
                       (fp_rs_ready && !fp1_active && !fp1_pending);
    wire fp_dispatch_lane = fp0_active || fp0_pending;
    wire fp0_capture = fp0_active && !fp0_busy;
    wire fp1_capture = fp1_active && !fp1_busy;
    wire cdb_valid;
    wire [2:0] cdb_tag;
    wire [31:0] cdb_value, cdb_pc;
    wire [4:0] cdb_rd;
    wire cdb_rob_valid, cdb_rs_valid, cdb_lsu_valid;
    wire [2:0] cdb_rob_tag, cdb_rs_tag, cdb_lsu_tag;
    wire [31:0] cdb_rob_value, cdb_rs_value, cdb_lsu_value;
    wire alu_busy, alu_eq, alu_slt;
    wire [31:0] alu_result;
    // Resolve renamed sources from the ROB or a same-cycle CDB wakeup.
    wire [31:0] issue_a = rat1
        ? ((q1_done || (cdb_valid && cdb_tag == rat1_tag))
           ? ((cdb_valid && cdb_tag == rat1_tag) ? cdb_value : q1_value)
           : i_rs1_value)
        : i_rs1_value;
    wire [31:0] issue_b = rat2
        ? ((q2_done || (cdb_valid && cdb_tag == rat2_tag))
           ? ((cdb_valid && cdb_tag == rat2_tag) ? cdb_value : q2_value)
           : i_rs2_value)
        : i_rs2_value;
    wire issue_wait_a = rat1 && !q1_done && !(cdb_valid && cdb_tag == rat1_tag);
    wire issue_wait_b = rat2 && !q2_done && !(cdb_valid && cdb_tag == rat2_tag);
    wire issue_wait_fa = i_frs1_en && frat1 && !qf1_done && !(cdb_valid && cdb_tag == frat1_tag);
    wire issue_wait_fb = i_frs2_en && frat2 && !qf2_done && !(cdb_valid && cdb_tag == frat2_tag);
    wire issue_wait_fc = i_frs3_en && frat3 && !qf3_done && !(cdb_valid && cdb_tag == frat3_tag);
    wire [31:0] issue_fa = !i_frs1_en ? 32'b0 :
        frat1 ? ((cdb_valid && cdb_tag == frat1_tag) ? cdb_value :
                 qf1_done ? qf1_value : i_frs1_value) : i_frs1_value;
    wire [31:0] issue_fb = !i_frs2_en ? 32'b0 :
        frat2 ? ((cdb_valid && cdb_tag == frat2_tag) ? cdb_value :
                 qf2_done ? qf2_value : i_frs2_value) : i_frs2_value;
    wire [31:0] issue_fc = !i_frs3_en ? 32'b0 :
        frat3 ? ((cdb_valid && cdb_tag == frat3_tag) ? cdb_value :
                 qf3_done ? qf3_value : i_frs3_value) : i_frs3_value;
    wire is_control = i_branch || i_jump;
    wire is_mem = i_legal && (i_memread || i_memwrite);
    wire is_fp_store = i_memwrite && i_inst[6:0] == 7'b0100111;
    wire is_fp_exec = i_fpu && !is_mem;
    wire [31:0] issue_mem_addr = issue_a + i_imm;
    wire [3:0] issue_mem_mask = i_memw ? 4'b1111 : i_memh ?
        (issue_mem_addr[1] ? 4'b1100 : 4'b0011) :
        issue_mem_addr[1:0] == 2'b00 ? 4'b0001 :
        issue_mem_addr[1:0] == 2'b01 ? 4'b0010 :
        issue_mem_addr[1:0] == 2'b10 ? 4'b0100 : 4'b1000;
    wire [31:0] issue_store_data = is_fp_store ? issue_fb : issue_b;
    // Form byte masks and position store data within the addressed cache word.
    wire [31:0] issue_cache_wdata = i_memw ? issue_store_data : i_memh ?
        (issue_mem_addr[1] ? {issue_store_data[15:0], 16'b0} :
         {16'b0, issue_store_data[15:0]}) :
        issue_mem_addr[1:0] == 2'b00 ? {24'b0, issue_store_data[7:0]} :
        issue_mem_addr[1:0] == 2'b01 ? {16'b0, issue_store_data[7:0], 8'b0} :
        issue_mem_addr[1:0] == 2'b10 ? {8'b0, issue_store_data[7:0], 16'b0} :
        {issue_store_data[7:0], 24'b0};
    // The address is meaningful only after its base register has resolved.
    // Do not turn a stale placeholder operand into an alignment trap.
    wire mem_misaligned = is_mem && !issue_wait_a &&
                         ((i_memalign[0] && issue_mem_addr[0]) ||
                          (i_memalign[1] && (issue_mem_addr[1] || issue_mem_addr[0])));
    wire mem_operands_ready = !issue_wait_a && (!i_memwrite || (is_fp_store ? !issue_wait_fb : !issue_wait_b));
    wire lsu_full, lsu_load_valid, lsu_store_valid, lsu_misaligned;
    wire [2:0] lsu_load_tag, lsu_store_tag;
    wire [4:0] lsu_load_rd;
    wire [31:0] lsu_load_pc, lsu_load_value, lsu_store_addr, lsu_store_data;
    wire [3:0] lsu_store_mask;
    wire store_commit_attempt;
    wire is_simple = i_valid && !i_nop && !is_mem && !is_control && !i_fpu && i_legal && !i_halt;
    wire is_csr_fp = i_fpu && (i_inst[6:0] == 7'b1110011);
    reg csr_barrier_state;
    wire csr_barrier = csr_barrier_state;
    wire can_issue = !rob_full && (!is_simple || !rs_full) && (!is_fp_exec || !fp_rs_full) &&
                     (!is_control || !rs_full) &&
                     (!is_mem || (mem_misaligned || (!lsu_full && mem_operands_ready))) &&
                     (!is_csr_fp || rob_empty) && (!csr_barrier || is_csr_fp);
    wire issue_fire = i_valid && !i_nop && can_issue && !o_stall;
    wire branch_inflight;
    reg branch_wait;
    assign branch_inflight = branch_wait;
    assign o_stall = (rob_full || ((is_simple || is_control) && rs_full) ||
                      (is_fp_exec && fp_rs_full) ||
                      (is_mem && i_valid && !mem_misaligned && (lsu_full || !mem_operands_ready)) ||
                      (branch_inflight && i_valid) || (is_csr_fp && !rob_empty) ||
                      (csr_barrier && !is_csr_fp && i_valid));

    // Rename integer and floating-point destinations and source operands.
    rat rat_inst (
        .i_clk(i_clk), .i_rst(i_rst), .i_issue(issue_fire && i_rd != 0 && i_legal && !i_branch && (!i_fpu || !i_frd_en)),
        .i_issue_rd(i_rd), .i_issue_tag(rob_alloc_tag),
        .i_commit(o_retire_valid && rob_head_rd_wen), .i_commit_rd(rob_head_rd), .i_commit_tag(rob_head_tag),
        .i_rs1(i_rs1), .i_rs2(i_rs2), .i_rs3(5'b0),
        .o_rs1_renamed(rat1), .o_rs1_tag(rat1_tag),
        .o_rs2_renamed(rat2), .o_rs2_tag(rat2_tag), .o_rs3_renamed(), .o_rs3_tag()
    );
    rat #(.ZERO_REG(0)) fp_rat_inst (
        .i_clk(i_clk), .i_rst(i_rst), .i_issue(issue_fire && i_frd_en && i_legal && (!is_mem || i_memread)),
        .i_issue_rd(i_frd), .i_issue_tag(rob_alloc_tag),
        .i_commit(o_retire_valid && rob_head_frd_wen && !rob_head_trap),
        .i_commit_rd(rob_head_frd), .i_commit_tag(rob_head_tag),
        .i_rs1(i_frs1), .i_rs2(i_frs2), .i_rs3(i_frs3),
        .o_rs1_renamed(frat1), .o_rs1_tag(frat1_tag),
        .o_rs2_renamed(frat2), .o_rs2_tag(frat2_tag),
        .o_rs3_renamed(frat3), .o_rs3_tag(frat3_tag)
    );
    // The ROB records issued work, accepts completions, and commits in order.
    rob rob_inst (
        .i_clk(i_clk), .i_rst(i_rst), .i_issue(issue_fire),
        .i_issue_done((!i_legal || (!is_simple && !is_control && !i_memread && !is_fp_exec)) || mem_misaligned),
        .i_issue_pc(i_pc), .i_issue_inst(i_inst), .i_issue_rd(i_rd),
        .i_issue_rd_wen(i_legal && !i_halt && !i_branch && (!i_fpu || !i_frd_en) && (!is_mem || i_memread) && i_rd != 0),
        .i_issue_frd(i_frd), .i_issue_frd_wen(i_frd_en && i_legal && (!is_mem || i_memread)),
        .i_issue_rs1(issue_a), .i_issue_rs2(issue_b),
        .i_issue_rs1_wait(issue_wait_a), .i_issue_rs1_tag(rat1_tag),
        .i_issue_rs2_wait(issue_wait_b), .i_issue_rs2_tag(rat2_tag),
        .i_issue_rs1_addr(i_rs1), .i_issue_rs2_addr(i_rs2),
        .i_issue_frs1_addr(i_frs1_en ? i_frs1 : 5'b0),
        .i_issue_frs2_addr(i_frs2_en ? i_frs2 : 5'b0),
        .i_issue_frs3_addr(i_frs3_en ? i_frs3 : 5'b0),
        .i_issue_frs1(issue_fa), .i_issue_frs2(issue_fb), .i_issue_frs3(issue_fc),
        .i_issue_frs1_wait(issue_wait_fa), .i_issue_frs1_tag(frat1_tag),
        .i_issue_frs2_wait(issue_wait_fb), .i_issue_frs2_tag(frat2_tag),
        .i_issue_frs3_wait(issue_wait_fc), .i_issue_frs3_tag(frat3_tag),
        .i_issue_trap(!i_legal || mem_misaligned), .i_issue_halt(i_halt), .i_issue_next_pc(i_pc + 32'd4),
        .i_issue_mem_addr(issue_mem_addr), .i_issue_mem_mask(issue_mem_mask),
        .i_issue_mem_ren(i_legal && i_memread && !mem_misaligned), .i_issue_mem_wen(i_legal && i_memwrite && !mem_misaligned),
        .i_issue_mem_wdata(issue_cache_wdata),
        .i_complete(cdb_rob_valid), .i_complete_tag(cdb_rob_tag), .i_complete_value(cdb_rob_value),
        .i_complete_trap(rob_complete_trap),
        .i_complete_fflags(rob_complete_fflags), .i_complete_fcsr_write(rob_complete_fcsr_write),
        .i_complete_fcsr_value(rob_complete_fcsr_value),
        .i_branch_resolve(o_redirect), .i_branch_tag(rs_tag), .i_branch_next_pc(o_redirect_pc),
        .o_full(rob_full), .o_empty(rob_empty), .o_issue_tag(rob_alloc_tag),
        .o_head_valid(rob_head_valid), .o_head_done(rob_head_done), .o_head_tag(rob_head_tag),
        .o_head_pc(rob_head_pc), .o_head_inst(rob_head_inst), .o_head_rd(rob_head_rd),
        .o_head_rd_wen(rob_head_rd_wen), .o_head_value(rob_head_value),
        .o_head_frd_wen(rob_head_frd_wen), .o_head_frd(rob_head_frd),
        .o_head_fflags(rob_head_fflags), .o_head_fcsr_write(rob_head_fcsr_write),
        .o_head_fcsr_value(rob_head_fcsr_value),
        .o_head_frs1_addr(rob_head_frs1_addr), .o_head_frs2_addr(rob_head_frs2_addr),
        .o_head_frs3_addr(rob_head_frs3_addr), .o_head_frs1(rob_head_frs1),
        .o_head_frs2(rob_head_frs2), .o_head_frs3(rob_head_frs3),
        .o_head_rs1(rob_head_rs1), .o_head_rs2(rob_head_rs2),
        .o_head_rs1_addr(rob_head_rs1_addr), .o_head_rs2_addr(rob_head_rs2_addr),
        .o_head_trap(rob_head_trap), .o_head_halt(rob_head_halt), .o_head_next_pc(rob_head_next_pc),
        .o_head_mem_addr(rob_head_mem_addr), .o_head_mem_mask(rob_head_mem_mask),
        .o_head_mem_ren(rob_head_mem_ren), .o_head_mem_wen(rob_head_mem_wen),
        .o_head_mem_rdata(rob_head_mem_rdata), .o_head_mem_wdata(rob_head_mem_wdata),
        .i_commit(o_retire_valid), .i_query_tag(query1), .i_query_tag2(query2),
        .i_query_tag3(queryf1), .i_query_tag4(queryf2), .i_query_tag5(queryf3),
        .o_query_valid(q1_valid), .o_query_done(q1_done), .o_query_value(q1_value),
        .o_query_valid2(q2_valid), .o_query_done2(q2_done), .o_query_value2(q2_value),
        .o_query_valid3(qf1_valid), .o_query_done3(qf1_done), .o_query_value3(qf1_value),
        .o_query_valid4(qf2_valid), .o_query_done4(qf2_done), .o_query_value4(qf2_value),
        .o_query_valid5(qf3_valid), .o_query_done5(qf3_done), .o_query_value5(qf3_value)
    );
    // Memory operations stay ordered in the LSU until completion or commit.
    lsu memory_queue (
        .i_clk(i_clk), .i_rst(i_rst), .i_issue(issue_fire && is_mem && !mem_misaligned),
        .o_full(lsu_full), .i_load(i_memread), .i_store(i_memwrite),
        .i_tag(rob_alloc_tag), .i_rd(i_frd_en ? i_frd : i_rd), .i_pc(i_pc), .i_addr(issue_mem_addr),
        .i_unsigned(i_memu), .i_size(i_memw ? 2'b10 : i_memh ? 2'b01 : 2'b00),
        .i_store_data(issue_cache_wdata), .i_mask(issue_mem_mask),
        .i_misaligned(1'b0), .i_cdb_valid(cdb_lsu_valid), .i_cdb_tag(cdb_lsu_tag), .i_cdb_value(cdb_lsu_value),
        .o_load_valid(lsu_load_valid), .o_load_tag(lsu_load_tag), .o_load_rd(lsu_load_rd),
        .o_load_pc(lsu_load_pc), .o_load_value(lsu_load_value),
        .o_store_valid(lsu_store_valid), .o_store_tag(lsu_store_tag), .o_store_addr(lsu_store_addr),
        .o_store_data(lsu_store_data), .o_store_mask(lsu_store_mask),
        .i_store_commit(store_commit_attempt), .i_cache_stall(i_cache_stall), .i_load_grant(cdb_load_grant),
        .i_cache_rdata(i_cache_rdata), .o_cache_ren(o_cache_ren), .o_cache_wen(o_cache_wen),
        .o_cache_addr(o_cache_addr), .o_cache_mask(o_cache_mask), .o_cache_wdata(o_cache_wdata),
        .o_misaligned_trap(lsu_misaligned)
    );
    // Reservation stations select ready work by age for execution.
    rs #(.DEPTH(4)) alu_rs (
        .i_clk(i_clk), .i_rst(i_rst), .i_issue(issue_fire && (is_simple || is_control)),
        .o_full(rs_full), .i_issue_tag(rob_alloc_tag), .i_issue_op(i_alu_opsel),
        .i_issue_pc(i_pc), .i_issue_inst(i_inst), .i_issue_a(issue_a), .i_issue_b(issue_b),
        .i_issue_a_wait(issue_wait_a), .i_issue_a_tag(rat1_tag),
        .i_issue_b_wait(issue_wait_b), .i_issue_b_tag(rat2_tag),
        .i_issue_c(32'b0), .i_issue_c_wait(1'b0), .i_issue_c_tag(3'b0),
        .i_issue_d(32'b0), .i_issue_d_wait(1'b0), .i_issue_d_tag(3'b0),
        .i_cdb_valid(cdb_rs_valid), .i_cdb_tag(cdb_rs_tag), .i_cdb_value(cdb_rs_value),
        .i_rob_head(rob_head_tag), .i_dispatch(alu_dispatch),
        .o_ready(rs_ready), .o_tag(rs_tag), .o_op(rs_op), .o_pc(rs_pc), .o_inst(rs_inst),
        .o_a(rs_a), .o_b(rs_b), .o_c(), .o_d()
    );

    rs #(.DEPTH(4)) fp_rs (
        .i_clk(i_clk), .i_rst(i_rst), .i_issue(issue_fire && is_fp_exec),
        .o_full(fp_rs_full), .i_issue_tag(rob_alloc_tag), .i_issue_op(3'b0),
        .i_issue_pc(i_pc), .i_issue_inst(i_inst), .i_issue_a(issue_fa), .i_issue_b(issue_fb),
        .i_issue_a_wait(issue_wait_fa), .i_issue_a_tag(frat1_tag),
        .i_issue_b_wait(issue_wait_fb), .i_issue_b_tag(frat2_tag),
        .i_issue_c(issue_fc), .i_issue_c_wait(issue_wait_fc), .i_issue_c_tag(frat3_tag),
        .i_issue_d(issue_a), .i_issue_d_wait(issue_wait_a), .i_issue_d_tag(rat1_tag),
        .i_cdb_valid(cdb_rs_valid), .i_cdb_tag(cdb_rs_tag), .i_cdb_value(cdb_rs_value),
        .i_rob_head(rob_head_tag), .i_dispatch(fp_dispatch),
        .o_ready(fp_rs_ready), .o_tag(fp_rs_tag), .o_op(), .o_pc(fp_rs_pc), .o_inst(fp_rs_inst),
        .o_a(fp_rs_a), .o_b(fp_rs_b), .o_c(fp_rs_c), .o_d(fp_rs_d)
    );

    wire fp_dec_frd_en;
    decoder fp_dispatch_decoder (
        .i_inst(fp_rs_inst), .o_frd_en(fp_dec_frd_en), .o_legal(), .o_halt(),
        .o_rs1(), .o_rs2(), .o_rd(), .o_immediate(), .o_op1_sel(), .o_op2_sel(),
        .o_alu_opsel(), .o_alu_sub(), .o_alu_unsigned(), .o_alu_arith(),
        .o_branch(), .o_jump(), .o_branch_equal(), .o_branch_unsigned(),
        .o_branch_invert(), .o_dmem_ren(), .o_dmem_wen(), .o_dmem_align(),
        .o_dmem_memb(), .o_dmem_memh(), .o_dmem_memw(), .o_dmem_memu(),
        .o_rd_sel(), .o_mext(), .o_fpu(), .o_frs1_en(), .o_frs2_en(),
        .o_frs3_en(), .o_rs3(), .o_pc_sel()
    );

    // Two FP lanes capture results independently before CDB arbitration.
    fpu fp_lane0 (
        .i_clk(i_clk), .i_rst(i_rst), .i_inst(fp0_inst), .i_valid(fp0_active),
        .i_advance(fp0_capture), .i_fcsr(fcsr), .i_frs1(fp0_a), .i_frs2(fp0_b),
        .i_frs3(fp0_c), .i_xrs1(fp0_x), .o_fp_result(fp0_fp_result),
        .o_int_result(fp0_int_result), .o_fflags(fp0_flags),
        .o_fcsr_write(fp0_fcsr_we), .o_fcsr_value(fp0_fcsr_calc),
        .o_busy(fp0_busy), .o_rm_trap(fp0_rm_trap)
    );
    fpu fp_lane1 (
        .i_clk(i_clk), .i_rst(i_rst), .i_inst(fp1_inst), .i_valid(fp1_active),
        .i_advance(fp1_capture), .i_fcsr(fcsr), .i_frs1(fp1_a), .i_frs2(fp1_b),
        .i_frs3(fp1_c), .i_xrs1(fp1_x), .o_fp_result(fp1_fp_result),
        .o_int_result(fp1_int_result), .o_fflags(fp1_flags),
        .o_fcsr_write(fp1_fcsr_we), .o_fcsr_value(fp1_fcsr_calc),
        .o_busy(fp1_busy), .o_rm_trap(fp1_rm_trap)
    );

    // Decode the selected reservation-station instruction for execution and
    // completion. These controls always correspond to rs_inst, rs_pc, and rs_tag.
    wire rs_dec_legal, rs_dec_halt, rs_dec_branch, rs_dec_jump;
    wire rs_dec_sub, rs_dec_unsigned, rs_dec_arith, rs_dec_mext;
    wire [4:0] rs_dec_rs1, rs_dec_rs2, rs_dec_rd, rs_dec_rd_sel;
    wire [31:0] rs_dec_imm;
    wire [2:0] rs_dec_opsel;
    wire rs_dec_pc_sel, rs_dec_op1pc, rs_dec_op2imm;
    wire rs_dec_beq, rs_dec_bu, rs_dec_binv;
    wire rs_dec_memread, rs_dec_memwrite, rs_dec_memb, rs_dec_memh;
    wire rs_dec_memw, rs_dec_memu;
    wire [1:0] rs_dec_align;
    decoder dispatch_decoder (
        .i_inst(rs_inst), .o_legal(rs_dec_legal), .o_halt(rs_dec_halt),
        .o_rs1(rs_dec_rs1), .o_rs2(rs_dec_rs2), .o_rd(rs_dec_rd),
        .o_immediate(rs_dec_imm), .o_op1_sel(rs_dec_op1pc), .o_op2_sel(rs_dec_op2imm),
        .o_alu_opsel(rs_dec_opsel), .o_alu_sub(rs_dec_sub), .o_alu_unsigned(rs_dec_unsigned),
        .o_alu_arith(rs_dec_arith), .o_branch(rs_dec_branch), .o_jump(rs_dec_jump),
        .o_branch_equal(rs_dec_beq), .o_branch_unsigned(rs_dec_bu), .o_branch_invert(rs_dec_binv),
        .o_dmem_ren(rs_dec_memread), .o_dmem_wen(rs_dec_memwrite), .o_dmem_align(rs_dec_align),
        .o_dmem_memb(rs_dec_memb), .o_dmem_memh(rs_dec_memh),
        .o_dmem_memw(rs_dec_memw), .o_dmem_memu(rs_dec_memu),
        .o_rd_sel(rs_dec_rd_sel), .o_mext(rs_dec_mext), .o_fpu(), .o_frs1_en(), .o_frs2_en(), .o_frs3_en(),
        .o_rs3(), .o_frd_en(), .o_pc_sel(rs_dec_pc_sel)
    );
    wire [31:0] alu_op1 = rs_dec_op1pc ? rs_pc : rs_a;
    wire [31:0] alu_op2 = rs_dec_branch ? rs_b : (rs_dec_op2imm ? rs_dec_imm : rs_b);
    // Keep an M-extension entry selected and its inputs stable until the
    // iterative unit has produced a result. Dispatch and result capture happen
    // together on the first ready cycle.
    assign alu_dispatch = rs_ready && !pending_valid && !alu_busy;
    alu shared_alu (
        .i_clk(i_clk), .i_rst(i_rst), .i_opsel(rs_dec_opsel), .i_sub(rs_dec_sub),
        .i_unsigned(rs_dec_unsigned), .i_arith(rs_dec_arith), .i_mext(rs_dec_mext), .i_advance(alu_dispatch),
        .i_op1(alu_op1), .i_op2(alu_op2), .o_result(alu_result), .o_eq(alu_eq), .o_slt(alu_slt), .o_busy(alu_busy)
    );
    wire branch_cond = rs_dec_beq ? alu_eq : (rs_dec_bu ? alu_slt : alu_slt);
    wire branch_taken = rs_dec_branch && (branch_cond ^ rs_dec_binv);
    assign o_redirect = alu_dispatch && (rs_dec_jump || branch_taken);
    assign o_redirect_pc = rs_dec_jump ? (rs_dec_pc_sel ? (rs_a + rs_dec_imm) : (rs_pc + rs_dec_imm)) : (rs_pc + rs_dec_imm);

    // Select one completion each cycle and broadcast its payload to consumers.
    cdb_arb arb (
        .i_head(rob_head_tag), .i_int_valid(pending_valid), .i_int_tag(pending_tag),
        .i_int_value(pending_value), .i_int_rd(pending_rd), .i_int_pc(pending_pc),
        .i_fp0_valid(fp0_cdb_valid), .i_fp0_tag(fp0_tag), .i_fp0_value(fp0_value),
        .i_fp0_rd(fp0_rd), .i_fp0_pc(fp0_pc),
        .i_fp1_valid(fp1_cdb_valid), .i_fp1_tag(fp1_tag), .i_fp1_value(fp1_value),
        .i_fp1_rd(fp1_rd), .i_fp1_pc(fp1_pc),
        .i_load_valid(lsu_load_valid), .i_load_tag(lsu_load_tag), .i_load_value(lsu_load_value),
        .i_load_rd(lsu_load_rd), .i_load_pc(lsu_load_pc),
        .o_int_grant(cdb_int_grant), .o_fp0_grant(cdb_fp0_grant), .o_fp1_grant(cdb_fp1_grant), .o_load_grant(cdb_load_grant),
        .o_valid(cdb_valid), .o_tag(cdb_tag), .o_value(cdb_value), .o_rd(cdb_rd), .o_pc(cdb_pc)
    );
    cdb broadcast (
        .i_valid(cdb_valid), .i_tag(cdb_tag), .i_value(cdb_value),
        .o_rob_valid(cdb_rob_valid), .o_rob_tag(cdb_rob_tag), .o_rob_value(cdb_rob_value),
        .o_rs_valid(cdb_rs_valid), .o_rs_tag(cdb_rs_tag), .o_rs_value(cdb_rs_value),
        .o_lsu_valid(cdb_lsu_valid), .o_lsu_tag(cdb_lsu_tag), .o_lsu_value(cdb_lsu_value)
    );
    assign o_complete_valid = cdb_valid;
    assign o_complete_tag = cdb_tag;
    assign o_complete_rd = cdb_rd;
    assign o_complete_value = cdb_value;
    assign o_complete_pc = cdb_pc;

    assign store_commit_attempt = rob_head_valid && rob_head_done && rob_head_mem_wen &&
                                  lsu_store_valid && (lsu_store_tag == rob_head_tag);
    assign o_retire_valid = rob_head_valid && rob_head_done &&
                            (!store_commit_attempt || !i_cache_stall);
    assign o_retire_pc = rob_head_pc;
    assign o_retire_inst = rob_head_inst;
    assign o_retire_trap = rob_head_trap;
    assign o_retire_halt = rob_head_halt;
    assign o_retire_rs1_addr = rob_head_rs1_addr;
    assign o_retire_rs2_addr = rob_head_rs2_addr;
    assign o_retire_rs1_data = rob_head_rs1;
    assign o_retire_rs2_data = rob_head_rs2;
    assign o_retire_rd = rob_head_rd_wen ? rob_head_rd : 5'b0;
    assign o_retire_value = rob_head_value;
    assign o_retire_next_pc = rob_head_next_pc;
    assign o_retire_mem_addr = {rob_head_mem_addr[31:2], 2'b00};
    assign o_retire_mem_mask = rob_head_mem_mask;
    assign o_retire_mem_ren = rob_head_mem_ren;
    assign o_retire_mem_wen = rob_head_mem_wen;
    assign o_retire_mem_rdata = rob_head_mem_rdata;
    assign o_retire_mem_wdata = rob_head_mem_wdata;
    assign o_retire_frs1_addr = rob_head_frs1_addr;
    assign o_retire_frs1_data = rob_head_frs1;
    assign o_retire_frs2_addr = rob_head_frs2_addr;
    assign o_retire_frs2_data = rob_head_frs2;
    assign o_retire_frs3_addr = rob_head_frs3_addr;
    assign o_retire_frs3_data = rob_head_frs3;
    assign o_retire_frd_wen = o_retire_valid && rob_head_frd_wen && !rob_head_trap;
    assign o_retire_frd = o_retire_frd_wen ? rob_head_frd : 5'b0;
    assign o_retire_frd_value = rob_head_value;
    assign o_retire_fflags = rob_head_fcsr_write ? rob_head_fcsr_value[4:0] :
        (rob_head_fflags | fcsr[4:0]);
    assign o_rd_wen = o_retire_valid && rob_head_rd_wen && !rob_head_trap;
    assign o_rd_waddr = rob_head_rd;
    assign o_rd_wdata = rob_head_value;
    assign o_frd_wen = o_retire_frd_wen;
    assign o_frd_waddr = rob_head_frd;
    assign o_frd_wdata = rob_head_value;

    // Track pending completions, branch serialization, and CSR ordering.
    always @(posedge i_clk) begin
        if (i_rst) begin
            pending_valid <= 1'b0;
            pending_tag <= 3'b0; pending_rd <= 5'b0;
            pending_value <= 32'b0; pending_pc <= 32'b0;
            branch_wait <= 1'b0;
            csr_barrier_state <= 1'b0;
            fp0_active <= 1'b0; fp1_active <= 1'b0;
            fp0_pending <= 1'b0; fp1_pending <= 1'b0;
            fp0_tag <= 3'b0; fp1_tag <= 3'b0;
            fp0_rd <= 5'b0; fp1_rd <= 5'b0;
            fp0_frd_wen <= 1'b0; fp1_frd_wen <= 1'b0;
            fp0_csr_write <= 1'b0; fp1_csr_write <= 1'b0;
            fp0_trap <= 1'b0; fp1_trap <= 1'b0;
            fp0_pc <= 32'b0; fp1_pc <= 32'b0;
            fp0_inst <= 32'b0; fp1_inst <= 32'b0;
            fp0_a <= 32'b0; fp0_b <= 32'b0; fp0_c <= 32'b0; fp0_x <= 32'b0;
            fp1_a <= 32'b0; fp1_b <= 32'b0; fp1_c <= 32'b0; fp1_x <= 32'b0;
            fp0_value <= 32'b0; fp1_value <= 32'b0;
            fp0_fflags <= 5'b0; fp1_fflags <= 5'b0;
            fp0_fcsr_data <= 8'b0; fp1_fcsr_data <= 8'b0;
        end else begin
            if (pending_valid && cdb_int_grant) pending_valid <= 1'b0;
            if (alu_dispatch) begin
                pending_valid <= 1'b1;
                pending_tag <= rs_tag;
                pending_rd <= rs_dec_branch ? 5'b0 : rs_dec_rd;
                pending_value <= (rs_dec_branch ? 32'b0 :
                                  rs_dec_jump ? rs_pc + 32'd4 :
                                  rs_dec_rd_sel[2] ? rs_pc + 32'd4 :
                                  rs_dec_rd_sel[1] ? rs_dec_imm : alu_result);
                pending_pc <= rs_pc;
                if (rs_dec_branch || rs_dec_jump) branch_wait <= 1'b0;
            end
            if (issue_fire && (i_branch || i_jump)) branch_wait <= 1'b1;
            if (issue_fire && is_csr_fp) csr_barrier_state <= 1'b1;
            if (o_retire_valid && rob_head_inst[6:0] == 7'b1110011)
                csr_barrier_state <= 1'b0;
            if (fp0_pending && cdb_fp0_grant) fp0_pending <= 1'b0;
            if (fp1_pending && cdb_fp1_grant) fp1_pending <= 1'b0;
            if (fp0_capture) begin
                fp0_active <= 1'b0; fp0_pending <= 1'b1;
                fp0_value <= fp0_frd_wen ? fp0_fp_result : fp0_int_result;
                fp0_fflags <= fp0_flags; fp0_csr_write <= fp0_fcsr_we;
                fp0_trap <= fp0_rm_trap;
                fp0_fcsr_data <= fp0_fcsr_calc;
            end
            if (fp1_capture) begin
                fp1_active <= 1'b0; fp1_pending <= 1'b1;
                fp1_value <= fp1_frd_wen ? fp1_fp_result : fp1_int_result;
                fp1_fflags <= fp1_flags; fp1_csr_write <= fp1_fcsr_we;
                fp1_trap <= fp1_rm_trap;
                fp1_fcsr_data <= fp1_fcsr_calc;
            end
            if (fp_dispatch && !fp_dispatch_lane) begin
                fp0_active <= 1'b1; fp0_tag <= fp_rs_tag; fp0_pc <= fp_rs_pc;
                fp0_inst <= fp_rs_inst; fp0_rd <= fp_rs_inst[11:7];
                fp0_frd_wen <= fp_dec_frd_en;
                fp0_a <= fp_rs_a; fp0_b <= fp_rs_b; fp0_c <= fp_rs_c; fp0_x <= fp_rs_d;
            end else if (fp_dispatch) begin
                fp1_active <= 1'b1; fp1_tag <= fp_rs_tag; fp1_pc <= fp_rs_pc;
                fp1_inst <= fp_rs_inst; fp1_rd <= fp_rs_inst[11:7];
                fp1_frd_wen <= fp_dec_frd_en;
                fp1_a <= fp_rs_a; fp1_b <= fp_rs_b; fp1_c <= fp_rs_c; fp1_x <= fp_rs_d;
            end
        end
    end

    // Apply FCSR updates only when their instruction retires without a trap.
    always @(posedge i_clk) begin
        if (i_rst)
            fcsr <= 8'b0;
        else if (o_retire_valid && !rob_head_trap) begin
            if (rob_head_fcsr_write)
                fcsr <= rob_head_fcsr_value;
            else
                fcsr[4:0] <= fcsr[4:0] | rob_head_fflags;
        end
    end
endmodule

`default_nettype wire
