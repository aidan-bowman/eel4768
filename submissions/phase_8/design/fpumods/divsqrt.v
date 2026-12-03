`default_nettype none

// Iterative finite binary32 divide and square-root datapath. The result uses
// the exponent/sign/significand/GRS layout consumed by fpu_rounder.
module fpu_divsqrt (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire        i_start,
    input  wire        i_sqrt,
    input  wire [31:0] i_a,
    input  wire [31:0] i_b,
    output reg  [37:0] o_value,
    output reg         o_busy,
    output reg         o_ready
);
    // Normalize each input using an explicit leading-one priority network and
    // a fixed-stage left shifter for subnormal fractions.
    wire [4:0] a_lead = i_a[22] ? 5'd22 : i_a[21] ? 5'd21 : i_a[20] ? 5'd20 : i_a[19] ? 5'd19 :
        i_a[18] ? 5'd18 : i_a[17] ? 5'd17 : i_a[16] ? 5'd16 : i_a[15] ? 5'd15 :
        i_a[14] ? 5'd14 : i_a[13] ? 5'd13 : i_a[12] ? 5'd12 : i_a[11] ? 5'd11 :
        i_a[10] ? 5'd10 : i_a[9] ? 5'd9 : i_a[8] ? 5'd8 : i_a[7] ? 5'd7 :
        i_a[6] ? 5'd6 : i_a[5] ? 5'd5 : i_a[4] ? 5'd4 : i_a[3] ? 5'd3 :
        i_a[2] ? 5'd2 : i_a[1] ? 5'd1 : 5'd0;
    wire [4:0] a_shift = 5'd23 - a_lead;
    wire [23:0] a_raw = {1'b0,i_a[22:0]};
    wire [23:0] a_s1 = a_shift[0] ? {a_raw[22:0],1'b0} : a_raw;
    wire [23:0] a_s2 = a_shift[1] ? {a_s1[21:0],2'b0} : a_s1;
    wire [23:0] a_s4 = a_shift[2] ? {a_s2[19:0],4'b0} : a_s2;
    wire [23:0] a_s8 = a_shift[3] ? {a_s4[15:0],8'b0} : a_s4;
    wire [23:0] a_s16 = a_shift[4] ? {a_s8[7:0],16'b0} : a_s8;
    wire [23:0] a_sig = i_a[30:23] != 0 ? {1'b1,i_a[22:0]} : a_s16;
    wire signed [9:0] a_normal_exp;
    wire signed [9:0] a_sub_shift;
    assign a_normal_exp[7:0] = i_a[30:23]; assign a_normal_exp[9:8] = 2'b0;
    assign a_sub_shift[4:0] = a_shift; assign a_sub_shift[9:5] = 5'b0;
    wire signed [9:0] a_exp = i_a[30:23] != 0 ? a_normal_exp - 10'sd127 : -10'sd126 - a_sub_shift;

    wire [4:0] b_lead = i_b[22] ? 5'd22 : i_b[21] ? 5'd21 : i_b[20] ? 5'd20 : i_b[19] ? 5'd19 :
        i_b[18] ? 5'd18 : i_b[17] ? 5'd17 : i_b[16] ? 5'd16 : i_b[15] ? 5'd15 :
        i_b[14] ? 5'd14 : i_b[13] ? 5'd13 : i_b[12] ? 5'd12 : i_b[11] ? 5'd11 :
        i_b[10] ? 5'd10 : i_b[9] ? 5'd9 : i_b[8] ? 5'd8 : i_b[7] ? 5'd7 :
        i_b[6] ? 5'd6 : i_b[5] ? 5'd5 : i_b[4] ? 5'd4 : i_b[3] ? 5'd3 :
        i_b[2] ? 5'd2 : i_b[1] ? 5'd1 : 5'd0;
    wire [4:0] b_shift = 5'd23 - b_lead;
    wire [23:0] b_raw = {1'b0,i_b[22:0]};
    wire [23:0] b_s1 = b_shift[0] ? {b_raw[22:0],1'b0} : b_raw;
    wire [23:0] b_s2 = b_shift[1] ? {b_s1[21:0],2'b0} : b_s1;
    wire [23:0] b_s4 = b_shift[2] ? {b_s2[19:0],4'b0} : b_s2;
    wire [23:0] b_s8 = b_shift[3] ? {b_s4[15:0],8'b0} : b_s4;
    wire [23:0] b_s16 = b_shift[4] ? {b_s8[7:0],16'b0} : b_s8;
    wire [23:0] b_sig = i_b[30:23] != 0 ? {1'b1,i_b[22:0]} : b_s16;
    wire signed [9:0] b_normal_exp;
    wire signed [9:0] b_sub_shift;
    assign b_normal_exp[7:0] = i_b[30:23]; assign b_normal_exp[9:8] = 2'b0;
    assign b_sub_shift[4:0] = b_shift; assign b_sub_shift[9:5] = 5'b0;
    wire signed [9:0] b_exp = i_b[30:23] != 0 ? b_normal_exp - 10'sd127 : -10'sd126 - b_sub_shift;

    reg sqrt_mode;
    reg [5:0] count;
    reg [49:0] dividend_shift;
    reg [49:0] quotient;
    reg [23:0] divisor;
    reg [24:0] div_remainder;
    reg signed [9:0] saved_a_exp;
    reg signed [9:0] saved_b_exp;
    reg saved_sign;
    reg [53:0] sqrt_rad_shift;
    reg [26:0] sqrt_root;
    reg [55:0] sqrt_remainder;

    wire [24:0] div_trial_remainder = {div_remainder[23:0], dividend_shift[49]};
    wire div_subtract = (div_trial_remainder >= {1'b0, divisor});
    wire [24:0] div_remainder_next = div_subtract ?
                                    (div_trial_remainder - {1'b0, divisor}) :
                                    div_trial_remainder;
    wire [49:0] quotient_next = {quotient[48:0], div_subtract};
    wire [26:0] quotient_raw = quotient_next[26:0];
    wire quotient_high = quotient_raw[26];
    wire [26:0] quotient_normalized = quotient_high ? quotient_raw :
                                      {quotient_raw[25:0], 1'b0};
    wire signed [9:0] quotient_exp = saved_a_exp - saved_b_exp -
                                      (quotient_high ? 10'sd0 : 10'sd1);
    wire [26:0] quotient_grs = {quotient_normalized[26:1],
                                quotient_normalized[0] | (|div_remainder_next)};

    wire [55:0] sqrt_trial_remainder = (sqrt_remainder << 2) |
                                        {54'b0, sqrt_rad_shift[53:52]};
    wire [28:0] sqrt_trial = {sqrt_root, 2'b01};
    wire sqrt_subtract = (sqrt_trial_remainder >= sqrt_trial);
    wire [55:0] sqrt_remainder_next = sqrt_subtract ?
                                      (sqrt_trial_remainder - {27'b0,sqrt_trial}) :
                                      sqrt_trial_remainder;
    wire [26:0] sqrt_root_next = {sqrt_root[25:0], sqrt_subtract};
    wire exponent_odd = saved_a_exp[0];
    wire signed [9:0] sqrt_exp = exponent_odd ?
                                  ((saved_a_exp - 10'sd1) >>> 1) :
                                  (saved_a_exp >>> 1);
    wire [26:0] sqrt_grs = {sqrt_root_next[26:1],
                            sqrt_root_next[0] | (|sqrt_remainder_next)};

    always @(posedge i_clk) begin
        if (i_rst) begin
            o_value <= 38'b0;
            o_busy <= 1'b0;
            o_ready <= 1'b0;
            sqrt_mode <= 1'b0;
            count <= 6'b0;
            dividend_shift <= 50'b0;
            quotient <= 50'b0;
            divisor <= 24'b0;
            div_remainder <= 25'b0;
            saved_a_exp <= 10'sd0;
            saved_b_exp <= 10'sd0;
            saved_sign <= 1'b0;
            sqrt_rad_shift <= 54'b0;
            sqrt_root <= 27'b0;
            sqrt_remainder <= 56'b0;
        end else begin
            o_ready <= 1'b0;
            if (i_start && !o_busy) begin
                sqrt_mode <= i_sqrt;
                count <= 6'b0;
                saved_a_exp <= a_exp;
                saved_b_exp <= b_exp;
                saved_sign <= i_a[31] ^ i_b[31];
                o_busy <= 1'b1;
                if (i_sqrt) begin
                    sqrt_rad_shift <= a_exp[0] ? {a_sig, 30'b0} : {1'b0, a_sig, 29'b0};
                    sqrt_root <= 27'b0;
                    sqrt_remainder <= 56'b0;
                end else begin
                    dividend_shift <= {a_sig, 26'b0};
                    quotient <= 50'b0;
                    divisor <= b_sig;
                    div_remainder <= 25'b0;
                end
            end else if (o_busy && sqrt_mode) begin
                sqrt_rad_shift <= sqrt_rad_shift << 2;
                sqrt_root <= sqrt_root_next;
                sqrt_remainder <= sqrt_remainder_next;
                if (count == 6'd26) begin
                    o_value <= {sqrt_exp, 1'b0, sqrt_grs};
                    o_busy <= 1'b0;
                    o_ready <= 1'b1;
                end else begin
                    count <= count + 1'b1;
                end
            end else if (o_busy) begin
                dividend_shift <= {dividend_shift[48:0], 1'b0};
                quotient <= quotient_next;
                div_remainder <= div_remainder_next;
                if (count == 6'd49) begin
                    o_value <= {quotient_exp, saved_sign, quotient_grs};
                    o_busy <= 1'b0;
                    o_ready <= 1'b1;
                end else begin
                    count <= count + 1'b1;
                end
            end
        end
    end
endmodule

`default_nettype wire
