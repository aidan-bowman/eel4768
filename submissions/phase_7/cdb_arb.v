`default_nettype none

// Four-source, one-grant CDB arbiter. Age is the modular distance from the
// current ROB head; the head itself is oldest (distance zero).
module cdb_arb (
    input  wire [2:0]  i_head,
    input  wire        i_int_valid,
    input  wire [2:0]  i_int_tag,
    input  wire [31:0] i_int_value,
    input  wire [4:0]  i_int_rd,
    input  wire [31:0] i_int_pc,
    input  wire        i_fp0_valid,
    input  wire [2:0]  i_fp0_tag,
    input  wire [31:0] i_fp0_value,
    input  wire [4:0]  i_fp0_rd,
    input  wire [31:0] i_fp0_pc,
    input  wire        i_fp1_valid,
    input  wire [2:0]  i_fp1_tag,
    input  wire [31:0] i_fp1_value,
    input  wire [4:0]  i_fp1_rd,
    input  wire [31:0] i_fp1_pc,
    input  wire        i_load_valid,
    input  wire [2:0]  i_load_tag,
    input  wire [31:0] i_load_value,
    input  wire [4:0]  i_load_rd,
    input  wire [31:0] i_load_pc,
    output wire        o_int_grant,
    output wire        o_fp0_grant,
    output wire        o_fp1_grant,
    output wire        o_load_grant,
    output wire        o_valid,
    output wire [2:0]  o_tag,
    output wire [31:0] o_value,
    output wire [4:0]  o_rd,
    output wire [31:0] o_pc
);
    
    // Compare each valid producer by modular age from the current ROB head.
    wire [2:0] int_age  = i_int_tag - i_head;
    wire [2:0] fp0_age  = i_fp0_tag - i_head;
    wire [2:0] fp1_age  = i_fp1_tag - i_head;
    wire [2:0] load_age = i_load_tag - i_head;

    // Earlier checks win ties, giving the integer lane deterministic priority.
    wire int_wins = i_int_valid &&
                    (!i_fp0_valid || (int_age <= fp0_age)) &&
                    (!i_fp1_valid || (int_age <= fp1_age)) &&
                    (!i_load_valid || (int_age <= load_age));

    wire fp0_wins = !int_wins && i_fp0_valid &&
                    (!i_fp1_valid || (fp0_age <= fp1_age)) &&
                    (!i_load_valid || (fp0_age <= load_age));

    wire fp1_wins = !int_wins && !fp0_wins && i_fp1_valid &&
                    (!i_load_valid || (fp1_age <= load_age));

    wire load_wins = !int_wins && !fp0_wins && !fp1_wins && i_load_valid;
    
    assign o_int_grant = int_wins;
    assign o_fp0_grant = fp0_wins;
    assign o_fp1_grant = fp1_wins;
    assign o_load_grant = load_wins;
    
    assign o_valid = int_wins | fp0_wins | fp1_wins | load_wins;
    // Select the granted producer's completion payload.
    assign o_tag = int_wins ? i_int_tag : fp0_wins ? i_fp0_tag :
                   fp1_wins ? i_fp1_tag : i_load_tag;
    assign o_value = int_wins ? i_int_value : fp0_wins ? i_fp0_value :
                     fp1_wins ? i_fp1_value : i_load_value;
    assign o_rd = int_wins ? i_int_rd : fp0_wins ? i_fp0_rd :
                  fp1_wins ? i_fp1_rd : i_load_rd;
    assign o_pc = int_wins ? i_int_pc : fp0_wins ? i_fp0_pc :
                  fp1_wins ? i_fp1_pc : i_load_pc;
    
endmodule

`default_nettype wire
