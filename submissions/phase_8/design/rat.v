`default_nettype none

// Integer register alias table for the eight-entry ROB. Tag zero is valid;
// the separate valid bits distinguish an unrenamed architectural register.
module rat #(
    parameter ZERO_REG = 1
) (
    input  wire       i_clk,
    input  wire       i_rst,
    input  wire       i_issue,
    input  wire [4:0] i_issue_rd,
    input  wire [2:0] i_issue_tag,
    input  wire       i_commit,
    input  wire [4:0] i_commit_rd,
    input  wire [2:0] i_commit_tag,
    input  wire [4:0] i_rs1,
    input  wire [4:0] i_rs2,
    input  wire [4:0] i_rs3,
    output wire       o_rs1_renamed,
    output wire [2:0] o_rs1_tag,
    output wire       o_rs2_renamed,
    output wire [2:0] o_rs2_tag,
    output wire       o_rs3_renamed,
    output wire [2:0] o_rs3_tag
);
    reg [31:0] valid;
    reg [2:0] tags [0:31];

    // Track the youngest in-flight writer for each architectural register.
    genvar g;
    generate for (g = 0; g < 32; g = g + 1) begin : rat_entries
        always @(posedge i_clk) begin
            if (i_rst) begin
                valid[g] <= 1'b0;
                tags[g] <= 3'b0;
            end else begin
                if (i_commit && (i_commit_rd == g) && valid[g] &&
                    (tags[g] == i_commit_tag))
                    valid[g] <= 1'b0;
                if (i_issue && (!ZERO_REG || (g != 0)) && (i_issue_rd == g)) begin
                    valid[g] <= 1'b1;
                    tags[g] <= i_issue_tag;
                end
            end
        end
    end endgenerate

    // Return producer tags for source operands, suppressing x0 when configured.
    assign o_rs1_renamed = (!ZERO_REG || (i_rs1 != 0)) && valid[i_rs1];
    assign o_rs2_renamed = (!ZERO_REG || (i_rs2 != 0)) && valid[i_rs2];
    assign o_rs1_tag = (ZERO_REG && (i_rs1 == 0)) ? 3'b0 : tags[i_rs1];
    assign o_rs2_tag = (ZERO_REG && (i_rs2 == 0)) ? 3'b0 : tags[i_rs2];
    assign o_rs3_renamed = (!ZERO_REG || (i_rs3 != 0)) && valid[i_rs3];
    assign o_rs3_tag = (ZERO_REG && (i_rs3 == 0)) ? 3'b0 : tags[i_rs3];
endmodule

`default_nettype wire
