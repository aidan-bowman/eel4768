`default_nettype none

module riscv_fv(input wire i_clk, input wire i_rst);
    // Unconstrained producers exercise CDB arbitration and register renaming.
    (* anyseq *) reg [2:0] head;
    (* anyseq *) reg int_v, fp0_v, fp1_v, load_v;
    (* anyseq *) reg [2:0] int_tag, fp0_tag, fp1_tag, load_tag;
    (* anyseq *) reg [31:0] int_value, fp0_value, fp1_value, load_value;
    (* anyseq *) reg [4:0] int_rd, fp0_rd, fp1_rd, load_rd;
    (* anyseq *) reg [31:0] int_pc, fp0_pc, fp1_pc, load_pc;
    (* anyseq *) reg issue, commit;
    (* anyseq *) reg [4:0] issue_rd, commit_rd;
    (* anyseq *) reg [2:0] issue_tag, commit_tag;
    reg [4:0] watch_rd;
    always @(posedge i_clk) watch_rd <= issue_rd;
    wire gi, gf0, gf1, gl, cv;
    wire [2:0] ct;
    wire [31:0] cvalue, cpc;
    wire [4:0] crd;
    wire r1v, r2v;
    wire [2:0] r1tag, r2tag;

    cdb_arb arb (
        .i_head(head),
        .i_int_valid(int_v), .i_int_tag(int_tag), .i_int_value(int_value),
        .i_int_rd(int_rd), .i_int_pc(int_pc),
        .i_fp0_valid(fp0_v), .i_fp0_tag(fp0_tag), .i_fp0_value(fp0_value),
        .i_fp0_rd(fp0_rd), .i_fp0_pc(fp0_pc),
        .i_fp1_valid(fp1_v), .i_fp1_tag(fp1_tag), .i_fp1_value(fp1_value),
        .i_fp1_rd(fp1_rd), .i_fp1_pc(fp1_pc),
        .i_load_valid(load_v), .i_load_tag(load_tag), .i_load_value(load_value),
        .i_load_rd(load_rd), .i_load_pc(load_pc),
        .o_int_grant(gi), .o_fp0_grant(gf0), .o_fp1_grant(gf1), .o_load_grant(gl),
        .o_valid(cv), .o_tag(ct), .o_value(cvalue), .o_rd(crd), .o_pc(cpc)
    );
    rat aliases (
        .i_clk(i_clk), .i_rst(i_rst), .i_issue(issue), .i_issue_rd(issue_rd), .i_issue_tag(issue_tag),
        .i_commit(commit), .i_commit_rd(commit_rd), .i_commit_tag(commit_tag),
        .i_rs1(watch_rd), .i_rs2(5'b0), .i_rs3(5'b0),
        .o_rs1_renamed(r1v), .o_rs1_tag(r1tag),
        .o_rs2_renamed(r2v), .o_rs2_tag(r2tag),
        .o_rs3_renamed(), .o_rs3_tag()
    );

`ifdef FORMAL
    // Assert one-hot grants, payload consistency, and same-cycle rename behavior.
    reg past_valid;
    initial past_valid = 1'b0;
    always @(posedge i_clk) past_valid <= 1'b1;
    always @(*) begin
        assert (!(gi && gf0));
        assert (!(gi && gf1));
        assert (!(gi && gl));
        assert (!(gf0 && gf1));
        assert (!(gf0 && gl));
        assert (!(gf1 && gl));
        assert (cv == (gi || gf0 || gf1 || gl));
        assert (!gi || int_v);
        assert (!gf0 || fp0_v);
        assert (!gf1 || fp1_v);
        assert (!gl || load_v);
        assert (!gi || ((ct == int_tag) && (cvalue == int_value) && (crd == int_rd) && (cpc == int_pc)));
        assert (!gf0 || ((ct == fp0_tag) && (cvalue == fp0_value) && (crd == fp0_rd) && (cpc == fp0_pc)));
        assert (!gf1 || ((ct == fp1_tag) && (cvalue == fp1_value) && (crd == fp1_rd) && (cpc == fp1_pc)));
        assert (!gl || ((ct == load_tag) && (cvalue == load_value) && (crd == load_rd) && (cpc == load_pc)));
        assert (!(r1v && (watch_rd == 0)));
        assert (!r2v);
    end
    always @(posedge i_clk) begin
        if (past_valid && !$past(i_rst) && $past(issue && (issue_rd != 0))) begin
            assert (r1v);
            assert (r1tag == $past(issue_tag));
        end
    end
`endif
endmodule

`default_nettype wire
