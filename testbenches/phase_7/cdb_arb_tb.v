`timescale 1ns/1ps
module cdb_arb_tb;
    reg [2:0] i_head;
    reg i_int_valid,i_fp0_valid,i_fp1_valid,i_load_valid;
    reg [2:0] i_int_tag,i_fp0_tag,i_fp1_tag,i_load_tag;
    reg [31:0] i_int_value,i_fp0_value,i_fp1_value,i_load_value;
    reg [4:0] i_int_rd,i_fp0_rd,i_fp1_rd,i_load_rd;
    reg [31:0] i_int_pc,i_fp0_pc,i_fp1_pc,i_load_pc;
    wire o_int_grant,o_fp0_grant,o_fp1_grant,o_load_grant,o_valid;
    wire [2:0] o_tag; wire [31:0] o_value,o_pc; wire [4:0] o_rd;
    cdb_arb dut(.*);
    initial begin
        i_head=0; i_int_valid=0; i_fp0_valid=0; i_fp1_valid=0; i_load_valid=0;
        i_int_tag=0; i_fp0_tag=0; i_fp1_tag=0; i_load_tag=0;
        i_int_value=32'h11; i_fp0_value=32'h22; i_fp1_value=32'h33; i_load_value=32'h44;
        i_int_rd=1; i_fp0_rd=2; i_fp1_rd=3; i_load_rd=4;
        i_int_pc=32'h101; i_fp0_pc=32'h202; i_fp1_pc=32'h303; i_load_pc=32'h404; #1;
        if (o_valid) $fatal(1,"empty arbiter asserted valid");
        i_head=3'd6; i_int_valid=1; i_int_tag=3'd1; // age 3
        i_fp0_valid=1; i_fp0_tag=3'd7; // age 1
        i_fp1_valid=1; i_fp1_tag=3'd0; // age 2
        i_load_valid=1; i_load_tag=3'd6; // age 0
        #1;
        if ({o_int_grant,o_fp0_grant,o_fp1_grant,o_load_grant} !== 4'b0001 ||
            !o_valid || o_tag!==3'd6 || o_value!==32'h44 || o_rd!==4 || o_pc!==32'h404)
            $fatal(1,"oldest producer was not selected");
        i_load_valid=0; #1;
        if ({o_int_grant,o_fp0_grant,o_fp1_grant,o_load_grant} !== 4'b0100 || o_tag!==3'd7)
            $fatal(1,"next-oldest producer was not selected");
        $display("cdb_arb_tb PASS"); $finish;
    end
endmodule
