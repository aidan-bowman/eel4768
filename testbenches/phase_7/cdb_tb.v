`timescale 1ns/1ps
module cdb_tb;
    reg i_valid; reg [2:0] i_tag; reg [31:0] i_value;
    wire o_rob_valid, o_rs_valid, o_lsu_valid;
    wire [2:0] o_rob_tag, o_rs_tag, o_lsu_tag;
    wire [31:0] o_rob_value, o_rs_value, o_lsu_value;
    cdb dut(.*);
    initial begin
        i_valid=0; i_tag=0; i_value=0; #1;
        if (o_rob_valid || o_rs_valid || o_lsu_valid) $fatal(1,"invalid broadcast asserted");
        i_valid=1; i_tag=3'd5; i_value=32'hdeadbeef; #1;
        if ({o_rob_valid,o_rs_valid,o_lsu_valid} !== 3'b111 ||
            {o_rob_tag,o_rs_tag,o_lsu_tag} !== {3{3'd5}} ||
            {o_rob_value,o_rs_value,o_lsu_value} !== {3{32'hdeadbeef}})
            $fatal(1,"CDB fanout mismatch");
        $display("cdb_tb PASS"); $finish;
    end
endmodule
