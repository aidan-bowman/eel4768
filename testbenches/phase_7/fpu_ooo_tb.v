`timescale 1ns/1ps
`default_nettype none

module fpu_ooo_tb;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    reg valid = 1'b0;
    reg [31:0] pc = 32'h00400000;
    reg [31:0] inst = 32'b0;
    reg ctrl_fpu = 1'b0, ctrl_frd_en = 1'b0;
    reg ctrl_frs1_en = 1'b0, ctrl_frs2_en = 1'b0, ctrl_frs3_en = 1'b0;
    reg ctrl_memread = 1'b0, ctrl_memwrite = 1'b0;
    reg [4:0] ctrl_frd = 5'b0, ctrl_frs1 = 5'b0, ctrl_frs2 = 5'b0, ctrl_frs3 = 5'b0;
    reg [4:0] ctrl_rs1 = 5'b0;
    reg [31:0] ctrl_rs1_value = 32'b0, ctrl_imm = 32'b0;
    reg [1:0] ctrl_memalign = 2'b0;
    reg ctrl_memw = 1'b0, ctrl_memb = 1'b0, ctrl_memu = 1'b0;
    reg [31:0] cache_rdata = 32'h41200000;
    wire cache_wen;
    wire [31:0] cache_wdata;
    wire stall;
    wire complete_valid;
    wire [2:0] complete_tag;
    wire [31:0] complete_value, complete_pc;
    wire retire_valid, retire_frd_wen;
    wire [31:0] retired_inst;
    wire [4:0] retire_frd;
    wire [31:0] retire_frd_value, retire_pc;
    reg [31:0] fp_regs [0:31];
    wire [31:0] frs1_value = fp_regs[inst[19:15]];
    wire [31:0] frs2_value = fp_regs[inst[24:20]];
    wire [31:0] frs3_value = fp_regs[inst[31:27]];
    integer complete_count = 0;
    integer retire_count = 0;
    integer cycle_count = 0;
    reg dual_active_seen = 1'b0;
    reg store_seen = 1'b0;
    reg [7:0] completed_tags = 8'b0;

    ooo_core dut (
        .i_clk(clk), .i_rst(rst), .i_valid(valid), .i_pc(pc), .i_inst(inst),
        .i_rs1(ctrl_rs1), .i_rs2(5'b0), .i_rs1_value(ctrl_rs1_value), .i_rs2_value(32'b0),
        .i_frs1_value(frs1_value), .i_frs2_value(frs2_value), .i_frs3_value(frs3_value),
        .i_frs1(ctrl_frs1), .i_frs2(ctrl_frs2), .i_frs3(ctrl_frs3),
        .i_frs1_en(ctrl_frs1_en), .i_frs2_en(ctrl_frs2_en), .i_frs3_en(ctrl_frs3_en),
        .i_fpu(ctrl_fpu), .i_frd_en(ctrl_frd_en), .i_frd(ctrl_frd),
        .i_imm(ctrl_imm), .i_rd(5'b0), .i_alu_opsel(3'b0), .i_alu_sub(1'b0),
        .i_alu_unsigned(1'b0), .i_alu_arith(1'b0), .i_mext(1'b0),
        .i_op1_pc_sel(1'b0), .i_op2_imm_sel(1'b0), .i_branch(1'b0),
        .i_branch_equal(1'b0), .i_branch_unsigned(1'b0), .i_branch_invert(1'b0),
        .i_jump(1'b0), .i_pc_alu_sel(1'b0), .i_memread(ctrl_memread), .i_memwrite(ctrl_memwrite),
        .i_memalign(ctrl_memalign), .i_memb(ctrl_memb), .i_memh(1'b0), .i_memw(ctrl_memw), .i_memu(ctrl_memu),
        .i_legal(1'b1), .i_halt(1'b0), .i_nop(!valid), .o_stall(stall),
        .o_redirect(), .o_redirect_pc(), .o_rd_wen(), .o_rd_waddr(), .o_rd_wdata(),
        .o_frd_wen(), .o_frd_waddr(), .o_frd_wdata(),
        .o_retire_valid(retire_valid), .o_retire_pc(retire_pc), .o_retire_inst(retired_inst),
        .o_retire_trap(), .o_retire_halt(), .o_retire_rs1_addr(), .o_retire_rs2_addr(),
        .o_retire_rs1_data(), .o_retire_rs2_data(), .o_retire_rd(), .o_retire_value(),
        .o_retire_next_pc(), .o_retire_mem_addr(), .o_retire_mem_mask(),
        .o_retire_mem_ren(), .o_retire_mem_wen(), .o_retire_mem_rdata(),
        .o_retire_mem_wdata(), .o_retire_frs1_addr(), .o_retire_frs1_data(),
        .o_retire_frs2_addr(), .o_retire_frs2_data(), .o_retire_frs3_addr(),
        .o_retire_frs3_data(), .o_retire_frd_wen(retire_frd_wen), .o_retire_frd(retire_frd),
        .o_retire_frd_value(retire_frd_value), .o_retire_fflags(),
        .i_cache_stall(1'b0), .i_cache_rdata(cache_rdata), .o_cache_ren(), .o_cache_wen(cache_wen),
        .o_cache_addr(), .o_cache_mask(), .o_cache_wdata(cache_wdata),
        .o_complete_valid(complete_valid), .o_complete_tag(complete_tag),
        .o_complete_rd(), .o_complete_value(complete_value), .o_complete_pc(complete_pc)
    );

    function [31:0] enc_fadd;
        input [4:0] rd;
        input [4:0] rs1;
        input [4:0] rs2;
        begin
            enc_fadd = {7'b0000000, rs2, rs1, 3'b000, rd, 7'b1010011};
        end
    endfunction

    task send_fp;
        input [4:0] rd;
        input [4:0] rs1;
        input [4:0] rs2;
        begin
            @(negedge clk);
            inst = enc_fadd(rd, rs1, rs2);
            ctrl_fpu = 1'b1; ctrl_frd_en = 1'b1;
            ctrl_frs1_en = 1'b1; ctrl_frs2_en = 1'b1; ctrl_frs3_en = 1'b0;
            ctrl_frs1 = rs1; ctrl_frs2 = rs2; ctrl_frs3 = 5'b0;
            ctrl_frd = rd; ctrl_memread = 1'b0; ctrl_memwrite = 1'b0;
            valid = 1'b1;
            while (stall) @(negedge clk);
            @(posedge clk);
            #1;
            valid = 1'b0;
            pc = pc + 32'd4;
        end
    endtask

    task send_flw;
        begin
            @(negedge clk);
            inst = {12'b0, 5'd0, 3'b010, 5'd6, 7'b0000111};
            ctrl_fpu = 1'b0; ctrl_frd_en = 1'b1; ctrl_frd = 5'd6;
            ctrl_frs1_en = 1'b0; ctrl_frs2_en = 1'b0; ctrl_frs3_en = 1'b0;
            ctrl_memread = 1'b1; ctrl_memwrite = 1'b0;
            ctrl_rs1 = 5'd1; ctrl_rs1_value = 32'h10010000; ctrl_imm = 32'b0;
            ctrl_memalign = 2'b10; ctrl_memw = 1'b1; ctrl_memb = 1'b0; ctrl_memu = 1'b1;
            valid = 1'b1;
            while (stall) @(negedge clk);
            @(posedge clk); #1; valid = 1'b0;
        end
    endtask

    task send_fsw;
        begin
            @(negedge clk);
            inst = {7'b0, 5'd6, 5'd1, 3'b010, 5'b0, 7'b0100111};
            ctrl_fpu = 1'b0; ctrl_frd_en = 1'b0; ctrl_frd = 5'b0;
            ctrl_frs1_en = 1'b0; ctrl_frs2_en = 1'b1; ctrl_frs3_en = 1'b0;
            ctrl_frs2 = 5'd6;
            ctrl_memread = 1'b0; ctrl_memwrite = 1'b1;
            ctrl_rs1 = 5'd1; ctrl_rs1_value = 32'h10010000; ctrl_imm = 32'b0;
            ctrl_memalign = 2'b10; ctrl_memw = 1'b1; ctrl_memb = 1'b0; ctrl_memu = 1'b0;
            valid = 1'b1;
            while (stall) @(negedge clk);
            @(posedge clk); #1; valid = 1'b0;
        end
    endtask

    always @(posedge clk) begin
        if (dut.fp0_active && dut.fp1_active) dual_active_seen <= 1'b1;
        if (complete_valid) begin
            complete_count <= complete_count + 1;
            if (complete_tag == 3'd1 && !completed_tags[0])
                $fatal(1, "younger simultaneous FP completion won CDB arbitration");
            completed_tags[complete_tag] <= 1'b1;
            if (complete_tag == 3'd0 || complete_tag == 3'd1) begin
                if (complete_value != 32'h40400000) $fatal(1, "bad independent FP result");
            end else if (complete_tag == 3'd2) begin
                if (complete_value != 32'h40000000) $fatal(1, "bad younger WAW result");
            end else if (complete_tag == 3'd3) begin
                if (complete_value != 32'h40800000) $fatal(1, "bad dependent FP result");
            end else if (complete_tag == 3'd4) begin
                if (complete_value != cache_rdata) $fatal(1, "bad floating-point load result");
            end else begin
                $fatal(1, "unexpected ROB tag on FP completion");
            end
        end
        if (retire_valid) begin
            retire_count <= retire_count + 1;
            if (retire_frd_wen) fp_regs[retire_frd] <= retire_frd_value;
        end
        if (cache_wen) begin
            store_seen <= 1'b1;
            if (cache_wdata != 32'h41200000)
                $fatal(1, "floating-point store data mismatch");
        end
    end

    initial begin
        fp_regs[2] = 32'h3f800000;
        fp_regs[4] = 32'h40000000;
        fp_regs[1] = 32'h10010000;
        repeat (3) @(posedge clk);
        rst = 1'b0;
        send_fp(5'd1, 5'd2, 5'd4);
        send_fp(5'd3, 5'd2, 5'd4);
        send_fp(5'd1, 5'd2, 5'd2);
        send_fp(5'd5, 5'd1, 5'd4);
        send_flw();
        send_fsw();
        while (retire_count < 5 && cycle_count < 500) begin
            @(posedge clk);
            cycle_count = cycle_count + 1;
        end
        #1;
        if (retire_count != 6) $fatal(1, "FP/memory instructions did not retire");
        if (complete_count != 5) $fatal(1, "FP/load completion count mismatch");
        if (!dual_active_seen) $fatal(1, "both FP execution lanes were not active together");
        if (!store_seen) $fatal(1, "floating-point store did not reach cache at commit");
        if (fp_regs[1] != 32'h40000000 || fp_regs[3] != 32'h40400000 ||
            fp_regs[5] != 32'h40800000) $fatal(1, "FP register file result mismatch");
        if (fp_regs[6] != cache_rdata) $fatal(1, "floating-point load did not update FP register");
        $display("PASS: dual FP lanes, dependency wakeup, FP load/store, and retirement");
        $finish;
    end
endmodule

`default_nettype wire
