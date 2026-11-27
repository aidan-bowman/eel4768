`default_nettype none

// Combinational instruction-memory frontend with a holding IF/ID register.
module fetch #(
    parameter RESET_ADDR = 32'h00400000,
    parameter NOP = 32'h00000013
) (
    input  wire        i_clk,
    input  wire        i_rst,
    input  wire        i_stall,
    input  wire        i_redirect,
    input  wire [31:0] i_redirect_pc,
    input  wire [31:0] i_imem_rdata,
    output wire [31:0] o_imem_raddr,
    output reg  [31:0] o_pc,
    output reg  [31:0] o_instr,
    output reg         o_nop
);
    // The PC drives the combinational memory address; outputs hold on stalls.
    reg [31:0] pc;
    assign o_imem_raddr = pc;
    // Redirects inject a bubble before fetching from the target address.
    always @(posedge i_clk) begin
        if (i_rst) begin
            pc <= RESET_ADDR;
            o_pc <= 32'b0;
            o_instr <= NOP;
            o_nop <= 1'b1;
        end else if (i_redirect) begin
            pc <= i_redirect_pc;
            o_pc <= 32'b0;
            o_instr <= NOP;
            o_nop <= 1'b1;
        end else if (!i_stall) begin
            o_pc <= pc;
            o_instr <= i_imem_rdata;
            o_nop <= 1'b0;
            pc <= pc + 32'd4;
        end
    end
endmodule

`default_nettype wire
