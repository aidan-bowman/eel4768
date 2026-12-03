`default_nettype none

// Common-data-bus fanout. The arbiter owns producer selection; this module
// names and distributes the single registered broadcast to all consumers.
module cdb (
    input  wire        i_valid,
    input  wire [2:0]  i_tag,
    input  wire [31:0] i_value,
    output wire        o_rob_valid,
    output wire [2:0]  o_rob_tag,
    output wire [31:0] o_rob_value,
    output wire        o_rs_valid,
    output wire [2:0]  o_rs_tag,
    output wire [31:0] o_rs_value,
    output wire        o_lsu_valid,
    output wire [2:0]  o_lsu_tag,
    output wire [31:0] o_lsu_value
);
    // Broadcast the selected completion unchanged to every consumer.
    assign o_rob_valid = i_valid;
    assign o_rs_valid = i_valid;
    assign o_lsu_valid = i_valid;
    assign o_rob_tag = i_tag;
    assign o_rs_tag = i_tag;
    assign o_lsu_tag = i_tag;
    assign o_rob_value = i_value;
    assign o_rs_value = i_value;
    assign o_lsu_value = i_value;
endmodule

`default_nettype wire
