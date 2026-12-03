`default_nettype none

// The floating-point unit implements the RISC-V F extension (single
// precision, IEEE 754-2008) and the Zicsr instructions for its control and
// status register fcsr. It sits in the execute stage beside the ALU and the
// multiply/divide unit, and decodes the details of its own instructions from
// the instruction word.
//
// The Phase 7 execution lane reads shared architectural fcsr state from the
// backend and returns proposed fcsr updates with its result. The ROB applies
// those updates only at in-order retirement.
module fpu (
    // Global clock.
    input  wire        i_clk,
    // Synchronous active-high reset for iterative execution sub-units.
    input  wire        i_rst,
    // The instruction word in the execute stage.
    input  wire [31:0] i_inst,
    // Asserted when i_inst is a valid, legal floating-point unit instruction
    // (decoder o_fpu): every OP-FP and fused multiply-add instruction and the
    // CSR instructions on fflags/frm/fcsr.
    input  wire        i_valid,
    // Pulse after a result is captured to release iterative execution state.
    input  wire        i_advance,
    input  wire [ 7:0] i_fcsr,
    // Floating-point source operands (rs1, rs2, rs3), raw IEEE bit patterns.
    input  wire [31:0] i_frs1,
    input  wire [31:0] i_frs2,
    input  wire [31:0] i_frs3,
    // Integer source operand (forwarded rs1), used by fmv.w.x, fcvt.s.w[u]
    // and the register forms of the CSR instructions.
    input  wire [31:0] i_xrs1,
    // Result for instructions that write a floating-point register.
    output wire [31:0] o_fp_result,
    // Result for instructions that write an integer register: fmv.x.w,
    // fclass.s, feq/flt/fle.s, fcvt.w[u].s, and the old CSR value.
    output wire [31:0] o_int_result,
    // The accrued exception flags as they will be after this instruction
    // (reported in the retire trace).
    output wire [ 4:0] o_fflags,
    output wire        o_fcsr_write,
    output wire [ 7:0] o_fcsr_value,
    // Asserted while a multi-cycle operation (fdiv.s/fsqrt.s) is in progress
    // and the instruction must stay in execute.
    output wire        o_busy,
    // Asserted when a rounding instruction selects the dynamic rounding mode
    // (rm = 111) while frm holds a reserved value (101-111). The instruction
    // traps as illegal and changes no state.
    output wire        o_rm_trap
);
    // ------------------------------------------------------------
    // Instruction decode and operand classification
    // ------------------------------------------------------------
    wire [23:0] op;
    wire [5:0] csr_op;
    wire [2:0] rm;
    wire [11:0] csr_addr;
    wire [9:0] rs1_mask;
    wire [9:0] rs2_mask;
    wire [9:0] rs3_mask;
    wire [2:0] effective_rm;

    fpu_decoder decoder (
        .i_inst(i_inst), .i_valid(i_valid), .o_op(op),
        .o_csr_op(csr_op), .o_rm(rm), .o_csr_addr(csr_addr)
    );
    classify classify_rs1 (.i_fp(i_frs1), .o_mask(rs1_mask));
    classify classify_rs2 (.i_fp(i_frs2), .o_mask(rs2_mask));
    classify classify_rs3 (.i_fp(i_frs3), .o_mask(rs3_mask));

    wire rs1_nan = rs1_mask[9] | rs1_mask[8];
    wire rs2_nan = rs2_mask[9] | rs2_mask[8];
    wire rs3_nan = rs3_mask[9] | rs3_mask[8];
    wire rs1_snan = rs1_mask[8];
    wire rs2_snan = rs2_mask[8];
    wire rs3_snan = rs3_mask[8];
    wire rs1_inf = rs1_mask[0] | rs1_mask[7];
    wire rs2_inf = rs2_mask[0] | rs2_mask[7];
    wire rs3_inf = rs3_mask[0] | rs3_mask[7];
    wire rs1_zero = rs1_mask[4] | rs1_mask[3];
    wire rs2_zero = rs2_mask[4] | rs2_mask[3];
    wire rs3_zero = rs3_mask[4] | rs3_mask[3];

    // Only operations that use the rm field can trap on a reserved dynamic
    // rounding mode. Sign injection, min/max, comparisons, moves, and CSR
    // operations do not use it.
    wire rounding_op = op[0] | op[1] | op[2] | op[3] | op[4] |
                       op[5] | op[6] | op[7] | op[8] |
                       op[18] | op[19] | op[20] | op[21];
    assign effective_rm = (rm == 3'b111) ? i_fcsr[7:5] : rm;
    assign o_rm_trap = i_valid && rounding_op && (rm == 3'b111) &&
                       (i_fcsr[7:5] >= 3'b101);

    // ------------------------------------------------------------
    // Multi-cycle add, multiply, and fused multiply-add datapath
    // ------------------------------------------------------------
    wire math_op = op[0] | op[1] | op[2] | op[5] | op[6] | op[7] | op[8];
    wire fused_op = op[5] | op[6] | op[7] | op[8];
    wire addsub_op = op[0] | op[1];
    wire product_op = op[2] | fused_op;
    wire product_sign = i_frs1[31] ^ i_frs2[31] ^ (op[7] | op[8]);
    wire add_b_sign = i_frs2[31] ^ op[1];
    wire fused_c_sign = i_frs3[31] ^ op[6] ^ op[8];
    wire product_invalid = product_op && ((rs1_inf && rs2_zero) || (rs2_inf && rs1_zero));
    wire add_inf_invalid = addsub_op && rs1_inf && rs2_inf &&
                           (i_frs1[31] != add_b_sign);
    wire fused_inf_invalid = fused_op && (rs1_inf || rs2_inf) && !product_invalid &&
                             rs3_inf && (product_sign != fused_c_sign);
    wire math_invalid = product_invalid | add_inf_invalid | fused_inf_invalid;
    wire product_inf = (rs1_inf || rs2_inf) && !product_invalid;
    wire product_zero = rs1_zero || rs2_zero;
    wire math_nan = rs1_nan || rs2_nan || (fused_op && rs3_nan);
    wire math_special = math_nan || math_invalid ||
                        (addsub_op && (rs1_inf || rs2_inf || rs1_zero || rs2_zero)) ||
                        (product_op && (product_inf || product_zero || (fused_op && rs3_inf)));
    wire [31:0] add_special_result =
        (rs1_inf || rs2_inf) ?
        {rs1_inf ? i_frs1[31] : add_b_sign, 8'hff, 23'b0} :
        (rs1_zero && rs2_zero) ?
        {((i_frs1[31] == add_b_sign) ? i_frs1[31] : (effective_rm == 3'b010)), 31'b0} :
        rs1_zero ? {add_b_sign, i_frs2[30:0]} : {i_frs1[31], i_frs1[30:0]};
    wire [31:0] product_special_result =
        product_inf ? {product_sign, 8'hff, 23'b0} :
        fused_op && !rs3_zero ? i_frs3 :
        fused_op && rs3_zero ?
        {((product_sign == fused_c_sign) ? product_sign : (effective_rm == 3'b010)), 31'b0} :
        {product_sign, 31'b0};
    wire [31:0] math_special_result = math_nan || math_invalid ? 32'h7fc00000 :
                                      addsub_op ? add_special_result : product_special_result;
    wire [4:0] math_special_fflags = (math_invalid || rs1_snan || rs2_snan ||
                                      (fused_op && rs3_snan)) ? 5'b10000 : 5'b0;
    wire math_active = math_op && !math_special;
    reg math_started;
    reg math_valid;
    wire math_start = math_active && !math_started && !math_valid && !o_rm_trap;

    // Reuse the multiply-add unit for addition by multiplying rs1 by 1.0.
    wire [31:0] math_a = (op[7] | op[8]) ? {~i_frs1[31], i_frs1[30:0]} :
                         (op[0] | op[1]) ? 32'h3f800000 : i_frs1;
    wire [31:0] math_b = (op[0] | op[1]) ? i_frs1 : i_frs2;
    wire [31:0] math_c = op[2] ? 32'b0 :
                         op[1] ? {~i_frs2[31], i_frs2[30:0]} :
                         (op[6] | op[8]) ? {~i_frs3[31], i_frs3[30:0]} :
                         (op[0] ? i_frs2 : i_frs3);
    wire math_add_en = !op[2];
    wire [37:0] math_intermediate;
    wire math_unit_busy;
    wire math_unit_ready;
    wire [31:0] math_result;
    wire [4:0] math_fflags;
    wire divsqrt_op = op[3] | op[4];
    reg divsqrt_started;
    reg divsqrt_valid;
    wire divsqrt_special = (op[4] && (rs1_nan || rs1_inf || rs1_zero ||
                                      (i_frs1[31] && !rs1_zero))) ||
                            (op[3] && (rs1_nan || rs2_nan ||
                                      (rs1_zero && rs2_zero) ||
                                      (rs1_inf && rs2_inf) || rs2_zero || rs2_inf ||
                                      rs1_inf || rs1_zero));
    wire divsqrt_invalid = (op[4] && i_frs1[31] && !rs1_zero && !rs1_nan) ||
                           (op[3] && ((rs1_zero && rs2_zero) || (rs1_inf && rs2_inf)));
    wire divsqrt_dz = op[3] && rs2_zero && !rs1_zero && !rs1_inf && !rs1_nan;
    wire [31:0] divsqrt_special_result =
        (rs1_nan || rs2_nan || divsqrt_invalid) ?
        32'h7fc00000 :
        op[4] ? (rs1_inf ? 32'h7f800000 : i_frs1) :
        (rs1_inf || rs2_zero) ? {(i_frs1[31] ^ i_frs2[31]), 8'hff, 23'b0} :
                                {(i_frs1[31] ^ i_frs2[31]), 31'b0};
    wire [4:0] divsqrt_special_fflags = divsqrt_invalid || rs1_snan || rs2_snan ?
                                         5'b10000 : (divsqrt_dz ? 5'b01000 : 5'b0);
    wire divsqrt_active = divsqrt_op && !divsqrt_special;
    wire divsqrt_start = divsqrt_active && !divsqrt_started && !divsqrt_valid && !o_rm_trap;
    wire [37:0] divsqrt_intermediate;
    wire divsqrt_unit_busy;
    wire divsqrt_unit_ready;
    wire [31:0] divsqrt_result;
    wire [4:0] divsqrt_fflags;

    fpu_multadd math_unit (
        .i_clk(i_clk), .i_rst(i_rst), .i_start(math_start),
        .i_rs1(math_a), .i_rs2(math_b), .i_rs3(math_c),
        .i_add_en(math_add_en), .o_prod(math_intermediate),
        .o_busy(math_unit_busy), .o_ready(math_unit_ready)
    );
    fpu_rounder rounder (
        .i_value(math_intermediate), .i_rm(effective_rm),
        .o_result(math_result), .o_fflags(math_fflags)
    );
    fpu_divsqrt divsqrt_unit (
        .i_clk(i_clk), .i_rst(i_rst), .i_start(divsqrt_start),
        .i_sqrt(op[4]), .i_a(i_frs1), .i_b(i_frs2),
        .o_value(divsqrt_intermediate), .o_busy(divsqrt_unit_busy),
        .o_ready(divsqrt_unit_ready)
    );
    fpu_rounder divsqrt_rounder (
        .i_value(divsqrt_intermediate), .i_rm(effective_rm),
        .o_result(divsqrt_result), .o_fflags(divsqrt_fflags)
    );

    // ------------------------------------------------------------
    // Integer and floating-point conversion datapaths
    // ------------------------------------------------------------
    // Integer-to-binary32 conversion. A priority chain finds the leading bit;
    // constant-distance stages normalize or right-shift with GRS tracking.
    wire int_conv_sign = !op[21] && i_xrs1[31];
    wire [31:0] int_conv_magnitude = int_conv_sign ? (~i_xrs1 + 32'd1) : i_xrs1;
    wire int_lead_valid = |int_conv_magnitude;
    wire [5:0] int_lead = int_conv_magnitude[31] ? 6'd31 : int_conv_magnitude[30] ? 6'd30 :
        int_conv_magnitude[29] ? 6'd29 : int_conv_magnitude[28] ? 6'd28 :
        int_conv_magnitude[27] ? 6'd27 : int_conv_magnitude[26] ? 6'd26 :
        int_conv_magnitude[25] ? 6'd25 : int_conv_magnitude[24] ? 6'd24 :
        int_conv_magnitude[23] ? 6'd23 : int_conv_magnitude[22] ? 6'd22 :
        int_conv_magnitude[21] ? 6'd21 : int_conv_magnitude[20] ? 6'd20 :
        int_conv_magnitude[19] ? 6'd19 : int_conv_magnitude[18] ? 6'd18 :
        int_conv_magnitude[17] ? 6'd17 : int_conv_magnitude[16] ? 6'd16 :
        int_conv_magnitude[15] ? 6'd15 : int_conv_magnitude[14] ? 6'd14 :
        int_conv_magnitude[13] ? 6'd13 : int_conv_magnitude[12] ? 6'd12 :
        int_conv_magnitude[11] ? 6'd11 : int_conv_magnitude[10] ? 6'd10 :
        int_conv_magnitude[9] ? 6'd9 : int_conv_magnitude[8] ? 6'd8 :
        int_conv_magnitude[7] ? 6'd7 : int_conv_magnitude[6] ? 6'd6 :
        int_conv_magnitude[5] ? 6'd5 : int_conv_magnitude[4] ? 6'd4 :
        int_conv_magnitude[3] ? 6'd3 : int_conv_magnitude[2] ? 6'd2 :
        int_conv_magnitude[1] ? 6'd1 : 6'd0;
    wire [5:0] int_left_distance = 6'd23 - int_lead;
    wire [5:0] int_right_distance = int_lead - 6'd23;
    wire [31:0] il1 = int_left_distance[0] ? {int_conv_magnitude[30:0],1'b0} : int_conv_magnitude;
    wire [31:0] il2 = int_left_distance[1] ? {il1[29:0],2'b0} : il1;
    wire [31:0] il4 = int_left_distance[2] ? {il2[27:0],4'b0} : il2;
    wire [31:0] il8 = int_left_distance[3] ? {il4[23:0],8'b0} : il4;
    wire [31:0] il16 = int_left_distance[4] ? {il8[15:0],16'b0} : il8;
    wire [31:0] ir1 = int_right_distance[0] ? {1'b0,int_conv_magnitude[31:1]} : int_conv_magnitude;
    wire int_sticky1 = int_right_distance[0] & int_conv_magnitude[0];
    wire [31:0] ir2 = int_right_distance[1] ? {2'b0,ir1[31:2]} : ir1;
    wire int_sticky2 = int_sticky1 | (int_right_distance[1] & (|ir1[1:0]));
    wire [31:0] ir4 = int_right_distance[2] ? {4'b0,ir2[31:4]} : ir2;
    wire int_sticky4 = int_sticky2 | (int_right_distance[2] & (|ir2[3:0]));
    wire [31:0] ir8 = int_right_distance[3] ? {8'b0,ir4[31:8]} : ir4;
    wire int_sticky8 = int_sticky4 | (int_right_distance[3] & (|ir4[7:0]));
    wire [23:0] int_sig_left = il16[23:0];
    wire [23:0] int_sig_right = ir8[23:0];
    wire int_guard = (int_right_distance == 6'd8) ? int_conv_magnitude[7] :
                     (int_right_distance == 6'd7) ? int_conv_magnitude[6] :
                     (int_right_distance == 6'd6) ? int_conv_magnitude[5] :
                     (int_right_distance == 6'd5) ? int_conv_magnitude[4] :
                     (int_right_distance == 6'd4) ? int_conv_magnitude[3] :
                     (int_right_distance == 6'd3) ? int_conv_magnitude[2] :
                     (int_right_distance == 6'd2) ? int_conv_magnitude[1] :
                     (int_right_distance == 6'd1) ? int_conv_magnitude[0] : 1'b0;
    wire int_sticky = (int_right_distance == 6'd8) ? (|int_conv_magnitude[6:0]) :
                      (int_right_distance == 6'd7) ? (|int_conv_magnitude[5:0]) :
                      (int_right_distance == 6'd6) ? (|int_conv_magnitude[4:0]) :
                      (int_right_distance == 6'd5) ? (|int_conv_magnitude[3:0]) :
                      (int_right_distance == 6'd4) ? (|int_conv_magnitude[2:0]) :
                      (int_right_distance == 6'd3) ? (|int_conv_magnitude[1:0]) :
                      (int_right_distance == 6'd2) ? int_conv_magnitude[0] : 1'b0;
    wire int_inexact = int_guard | int_sticky;
    wire [23:0] int_sig = (int_lead > 6'd23) ? int_sig_right : int_sig_left;
    wire int_round_inc = (effective_rm == 3'b000) ? (int_guard & (int_sticky | int_sig[0])) :
                         (effective_rm == 3'b010) ? (int_conv_sign & int_inexact) :
                         (effective_rm == 3'b011) ? (!int_conv_sign & int_inexact) :
                         (effective_rm == 3'b100) ? int_guard : 1'b0;
    wire [24:0] int_rounded = {1'b0,int_sig} + {24'b0,int_round_inc};
    wire [7:0] int_exponent_field = {2'b0,int_lead} + 8'd127 + {7'b0,int_rounded[24]};
    wire [36:0] int_to_fp_conv = {4'b0, int_inexact, int_conv_sign,
        int_lead_valid ? int_exponent_field : 8'b0,
        int_lead_valid ? (int_rounded[24] ? int_rounded[23:1] : int_rounded[22:0]) : 23'b0};

    // Binary32-to-integer conversion. Right-shift stages retain guard and
    // sticky information for all rounding modes; left shifts use fixed stages.
    wire fp_conv_sign = i_frs1[31];
    wire [7:0] fp_conv_exp_field = i_frs1[30:23];
    wire [23:0] fp_conv_sig = fp_conv_exp_field == 0 ? {1'b0,i_frs1[22:0]} : {1'b1,i_frs1[22:0]};
    wire signed [10:0] fp_normal_exponent;
    assign fp_normal_exponent[7:0] = fp_conv_exp_field;
    assign fp_normal_exponent[10:8] = 3'b0;
    wire signed [10:0] fp_conv_exponent = fp_conv_exp_field == 0 ? -11'sd126 :
        fp_normal_exponent - 11'sd127;
    wire signed [10:0] fp_left_distance_signed = fp_conv_exponent - 11'sd23;
    wire signed [10:0] fp_right_distance_signed = 11'sd23 - fp_conv_exponent;
    wire [5:0] fp_left_distance = fp_left_distance_signed[5:0];
    wire [5:0] fp_right_distance = fp_right_distance_signed[5:0];
    wire [63:0] fp_left0 = {40'b0,fp_conv_sig};
    wire [63:0] fl1 = fp_left_distance[0] ? {fp_left0[62:0],1'b0} : fp_left0;
    wire [63:0] fl2 = fp_left_distance[1] ? {fl1[61:0],2'b0} : fl1;
    wire [63:0] fl4 = fp_left_distance[2] ? {fl2[59:0],4'b0} : fl2;
    wire [63:0] fl8 = fp_left_distance[3] ? {fl4[55:0],8'b0} : fl4;
    wire [23:0] fr1 = fp_right_distance[0] ? {1'b0,fp_conv_sig[23:1]} : fp_conv_sig;
    wire fs1 = fp_right_distance[0] & fp_conv_sig[0];
    wire [23:0] fr2 = fp_right_distance[1] ? {2'b0,fr1[23:2]} : fr1;
    wire fs2 = fs1 | (fp_right_distance[1] & (|fr1[1:0]));
    wire [23:0] fr4 = fp_right_distance[2] ? {4'b0,fr2[23:4]} : fr2;
    wire fs4 = fs2 | (fp_right_distance[2] & (|fr2[3:0]));
    wire [23:0] fr8 = fp_right_distance[3] ? {8'b0,fr4[23:8]} : fr4;
    wire fs8 = fs4 | (fp_right_distance[3] & (|fr4[7:0]));
    wire [23:0] fr16 = fp_right_distance[4] ? {16'b0,fr8[23:16]} : fr8;
    wire fs16 = fs8 | (fp_right_distance[4] & (|fr8[15:0]));
    wire fp_guard = (fp_right_distance_signed == 11'sd24) ? fp_conv_sig[23] :
                     (fp_right_distance_signed == 11'sd23) ? fp_conv_sig[22] :
                     (fp_right_distance_signed == 11'sd22) ? fp_conv_sig[21] :
                     (fp_right_distance_signed == 11'sd21) ? fp_conv_sig[20] :
                     (fp_right_distance_signed == 11'sd20) ? fp_conv_sig[19] :
                     (fp_right_distance_signed == 11'sd19) ? fp_conv_sig[18] :
                     (fp_right_distance_signed == 11'sd18) ? fp_conv_sig[17] :
                     (fp_right_distance_signed == 11'sd17) ? fp_conv_sig[16] :
                     (fp_right_distance_signed == 11'sd16) ? fp_conv_sig[15] :
                     (fp_right_distance_signed == 11'sd15) ? fp_conv_sig[14] :
                     (fp_right_distance_signed == 11'sd14) ? fp_conv_sig[13] :
                     (fp_right_distance_signed == 11'sd13) ? fp_conv_sig[12] :
                     (fp_right_distance_signed == 11'sd12) ? fp_conv_sig[11] :
                     (fp_right_distance_signed == 11'sd11) ? fp_conv_sig[10] :
                     (fp_right_distance_signed == 11'sd10) ? fp_conv_sig[9] :
                     (fp_right_distance_signed == 11'sd9) ? fp_conv_sig[8] :
                     (fp_right_distance_signed == 11'sd8) ? fp_conv_sig[7] :
                     (fp_right_distance_signed == 11'sd7) ? fp_conv_sig[6] :
                     (fp_right_distance_signed == 11'sd6) ? fp_conv_sig[5] :
                     (fp_right_distance_signed == 11'sd5) ? fp_conv_sig[4] :
                     (fp_right_distance_signed == 11'sd4) ? fp_conv_sig[3] :
                     (fp_right_distance_signed == 11'sd3) ? fp_conv_sig[2] :
                     (fp_right_distance_signed == 11'sd2) ? fp_conv_sig[1] :
                     (fp_right_distance_signed == 11'sd1) ? fp_conv_sig[0] : 1'b0;
    wire fp_sticky = (fp_right_distance_signed > 11'sd24) ? (|fp_conv_sig) :
                     (fp_right_distance_signed == 11'sd24) ? (|fp_conv_sig[22:0]) :
                     (fp_right_distance_signed == 11'sd23) ? (|fp_conv_sig[21:0]) :
                     (fp_right_distance_signed == 11'sd22) ? (|fp_conv_sig[20:0]) :
                     (fp_right_distance_signed == 11'sd21) ? (|fp_conv_sig[19:0]) :
                     (fp_right_distance_signed == 11'sd20) ? (|fp_conv_sig[18:0]) :
                     (fp_right_distance_signed == 11'sd19) ? (|fp_conv_sig[17:0]) :
                     (fp_right_distance_signed == 11'sd18) ? (|fp_conv_sig[16:0]) :
                     (fp_right_distance_signed == 11'sd17) ? (|fp_conv_sig[15:0]) :
                     (fp_right_distance_signed == 11'sd16) ? (|fp_conv_sig[14:0]) :
                     (fp_right_distance_signed == 11'sd15) ? (|fp_conv_sig[13:0]) :
                     (fp_right_distance_signed == 11'sd14) ? (|fp_conv_sig[12:0]) :
                     (fp_right_distance_signed == 11'sd13) ? (|fp_conv_sig[11:0]) :
                     (fp_right_distance_signed == 11'sd12) ? (|fp_conv_sig[10:0]) :
                     (fp_right_distance_signed == 11'sd11) ? (|fp_conv_sig[9:0]) :
                     (fp_right_distance_signed == 11'sd10) ? (|fp_conv_sig[8:0]) :
                     (fp_right_distance_signed == 11'sd9) ? (|fp_conv_sig[7:0]) :
                     (fp_right_distance_signed == 11'sd8) ? (|fp_conv_sig[6:0]) :
                     (fp_right_distance_signed == 11'sd7) ? (|fp_conv_sig[5:0]) :
                     (fp_right_distance_signed == 11'sd6) ? (|fp_conv_sig[4:0]) :
                     (fp_right_distance_signed == 11'sd5) ? (|fp_conv_sig[3:0]) :
                     (fp_right_distance_signed == 11'sd4) ? (|fp_conv_sig[2:0]) :
                     (fp_right_distance_signed == 11'sd3) ? (|fp_conv_sig[1:0]) :
                     (fp_right_distance_signed == 11'sd2) ? (|fp_conv_sig[0:0]) :
                     (fp_right_distance_signed == 11'sd1) ? 1'b0 : 1'b0;
    wire [63:0] fp_magnitude = fp_conv_exponent > 11'sd31 ? 64'h0000000100000000 :
        fp_conv_exponent >= 11'sd23 ? fl8 :
        (fp_right_distance_signed > 11'sd0 && fp_right_distance_signed < 11'sd24) ? {40'b0,fr16} : 64'b0;
    wire fp_inexact = (fp_conv_exponent < 11'sd23) & (fp_guard | fp_sticky);
    wire fp_round_inc = (effective_rm == 3'b000) ? (fp_guard & (fp_sticky | fp_magnitude[0])) :
                        (effective_rm == 3'b010) ? (fp_conv_sign & fp_inexact) :
                        (effective_rm == 3'b011) ? (!fp_conv_sign & fp_inexact) :
                        (effective_rm == 3'b100) ? fp_guard : 1'b0;
    wire [63:0] fp_rounded_magnitude = fp_magnitude + {63'b0,fp_round_inc};
    wire fp_to_int_invalid = (fp_conv_exp_field == 8'hff) || (fp_conv_exponent > 11'sd31) ||
        (!op[19] && ((!fp_conv_sign && fp_rounded_magnitude > 64'h000000007fffffff) ||
                     (fp_conv_sign && fp_rounded_magnitude > 64'h0000000080000000))) ||
        (op[19] && fp_conv_sign && (|i_frs1[30:0]) && (fp_rounded_magnitude != 0)) ||
        (op[19] && !fp_conv_sign && fp_rounded_magnitude > 64'h00000000ffffffff);
    wire [31:0] fp_to_int_invalid_result = (fp_conv_exp_field == 8'hff && (|i_frs1[22:0])) ?
        (op[19] ? 32'hffffffff : 32'h7fffffff) :
        op[19] ? (fp_conv_sign ? 32'b0 : 32'hffffffff) :
                 (fp_conv_sign ? 32'h80000000 : 32'h7fffffff);
    wire [31:0] fp_to_int_valid_result = (!op[19] && fp_conv_sign) ?
        (~fp_rounded_magnitude[31:0] + 32'd1) : fp_rounded_magnitude[31:0];
    wire [36:0] fp_to_int_conv = {fp_to_int_invalid,3'b0,
        (fp_inexact && !fp_to_int_invalid),
        fp_to_int_invalid ? fp_to_int_invalid_result : fp_to_int_valid_result};

    always @(posedge i_clk) begin
        if (i_rst) begin
            math_started <= 1'b0;
            math_valid <= 1'b0;
        end else if (i_advance) begin
            math_started <= 1'b0;
            math_valid <= 1'b0;
        end else begin
            if (math_start)
                math_started <= 1'b1;
            if (math_unit_ready)
                math_valid <= 1'b1;
        end
    end

    always @(posedge i_clk) begin
        if (i_rst) begin
            divsqrt_started <= 1'b0;
            divsqrt_valid <= 1'b0;
        end else if (i_advance) begin
            divsqrt_started <= 1'b0;
            divsqrt_valid <= 1'b0;
        end else begin
            if (divsqrt_start)
                divsqrt_started <= 1'b1;
            if (divsqrt_unit_ready)
                divsqrt_valid <= 1'b1;
        end
    end

    assign o_busy = !o_rm_trap &&
                    ((math_active && !math_valid) || (divsqrt_active && !divsqrt_valid));

    // ------------------------------------------------------------
    // Floating-point control and status register
    // ------------------------------------------------------------

    // CSR reads return the old value. Register and immediate CSR forms share
    // the same update logic; immediate forms use the instruction's zimm field.
    wire [31:0] csr_old = (csr_addr == 12'h001) ? {27'b0, i_fcsr[4:0]} :
                          (csr_addr == 12'h002) ? {29'b0, i_fcsr[7:5]} :
                          {24'b0, i_fcsr};
    wire csr_write = |csr_op;
    wire csr_imm = csr_op[3] | csr_op[4] | csr_op[5];
    wire [31:0] csr_source = csr_imm ? {27'b0, i_inst[19:15]} : i_xrs1;
    wire [31:0] csr_new = (csr_op[0] | csr_op[3]) ? csr_source :
                          (csr_op[1] | csr_op[4]) ? (csr_old | csr_source) :
                          (csr_old & ~csr_source);

    assign o_fcsr_write = csr_write;
    assign o_fcsr_value = (csr_addr == 12'h001) ? {i_fcsr[7:5], csr_new[4:0]} :
                          (csr_addr == 12'h002) ? {csr_new[2:0], i_fcsr[4:0]} :
                          csr_new[7:0];

    // ------------------------------------------------------------
    // Comparisons and min/max
    // ------------------------------------------------------------

    wire cmp_result;
    wire cmp_nv;
    compare compare_unit (
        .i_rm(rm), .i_rs1(i_frs1), .i_rs1_mask(rs1_mask),
        .i_rs2(i_frs2), .i_rs2_mask(rs2_mask),
        .o_out(cmp_result), .o_nv(cmp_nv)
    );

    // IEEE ordering by sign and magnitude, with explicit zero and NaN cases.
    // RISC-V min/max returns the numeric operand when only one input is NaN,
    // and the canonical NaN when both inputs are NaN.
    wire numeric_lt = (i_frs1[31] != i_frs2[31]) ? i_frs1[31] :
                      i_frs1[31] ? (i_frs1[30:0] > i_frs2[30:0]) :
                                   (i_frs1[30:0] < i_frs2[30:0]);
    wire minmax_lt = rs1_nan ? 1'b0 : rs2_nan ? 1'b1 :
                     (rs1_zero && rs2_zero) ? i_frs1[31] : numeric_lt;
    wire [31:0] minmax_result = rs1_nan && rs2_nan ? 32'h7fc00000 :
                                rs1_nan ? i_frs2 :
                                rs2_nan ? i_frs1 :
                                ((op[12] ? minmax_lt : ~minmax_lt) ?
                                 i_frs1 : i_frs2);

    // ------------------------------------------------------------
    // Result selection
    // ------------------------------------------------------------

    // Result selection for arithmetic, conversion, comparison, move, and CSR
    // datapaths. Invalid arithmetic cases use the canonical quiet NaN.
    // Sign-injection instructions always take the magnitude from rs1 and
    // derive the result sign from the sign bits of rs1 and rs2.
    assign o_fp_result = op[9]  ? {i_frs2[31], i_frs1[30:0]} :
                         op[10] ? {~i_frs2[31], i_frs1[30:0]} :
                         op[11] ? {i_frs1[31] ^ i_frs2[31], i_frs1[30:0]} :
                         (op[12] | op[13]) ? minmax_result :
                         math_op ? (math_special ? math_special_result : math_result) :
                         divsqrt_op ? (divsqrt_special ? divsqrt_special_result : divsqrt_result) :
                         (op[20] | op[21]) ? int_to_fp_conv[31:0] :
                         op[23] ? i_xrs1 : 32'b0;

    assign o_int_result = op[14] | op[15] | op[16] ? {31'b0, cmp_result} :
                          op[17] ? {22'b0, rs1_mask} :
                          op[22] ? i_frs1 :
                          (op[18] | op[19]) ? fp_to_int_conv[31:0] :
                          csr_write ? csr_old : 32'b0;

    wire [4:0] fflags_csr_result = (csr_write &&
                                     ((csr_addr == 12'h001) || (csr_addr == 12'h003))) ?
                                    csr_new[4:0] : i_fcsr[4:0];
    assign o_fflags = csr_write ? fflags_csr_result :
                      (math_op ? (i_fcsr[4:0] | (math_special ? math_special_fflags : math_fflags)) :
                      divsqrt_op ? (i_fcsr[4:0] | (divsqrt_special ? divsqrt_special_fflags : divsqrt_fflags)) :
                      ((op[18] | op[19]) ? (i_fcsr[4:0] | fp_to_int_conv[36:32]) :
                      ((op[20] | op[21]) ? (i_fcsr[4:0] | int_to_fp_conv[36:32]) :
                      ((op[14] | op[15] | op[16]) ? (i_fcsr[4:0] | {cmp_nv, 4'b0}) :
                      ((op[12] | op[13]) ? (i_fcsr[4:0] | ((rs1_mask[8] | rs2_mask[8]) ? 5'b10000 : 5'b0)) :
                       i_fcsr[4:0])))));

endmodule

`default_nettype wire
