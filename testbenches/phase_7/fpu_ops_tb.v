`timescale 1ns/1ps
`default_nettype none

module fpu_ops_tb;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;
    reg [31:0] inst = 32'b0;
    reg valid = 1'b0;
    reg advance = 1'b0;
    reg [7:0] fcsr = 8'b0;
    reg [31:0] a = 32'b0, b = 32'b0, c = 32'b0, x = 32'b0;
    wire [31:0] fp_result, int_result;
    wire [4:0] fflags;
    wire fcsr_write, busy, rm_trap;
    wire [7:0] fcsr_value;

    fpu dut (
        .i_clk(clk), .i_rst(rst), .i_inst(inst), .i_valid(valid),
        .i_advance(advance), .i_fcsr(fcsr), .i_frs1(a), .i_frs2(b), .i_frs3(c),
        .i_xrs1(x), .o_fp_result(fp_result), .o_int_result(int_result),
        .o_fflags(fflags), .o_fcsr_write(fcsr_write), .o_fcsr_value(fcsr_value),
        .o_busy(busy), .o_rm_trap(rm_trap)
    );

    task run_op;
        input [31:0] instruction;
        input [31:0] in_a, in_b, in_c, in_x;
        input check_fp;
        input check_int;
        input [31:0] expected_fp, expected_int;
        input check_csr;
        input [7:0] expected_csr;
        input check_flags;
        input [4:0] expected_flags;
        integer ticks;
        begin
            @(negedge clk);
            inst = instruction; a = in_a; b = in_b; c = in_c; x = in_x;
            valid = 1'b1; advance = 1'b0;
            @(posedge clk);
            ticks = 0;
            while (busy && ticks < 300) begin
                @(negedge clk);
                ticks = ticks + 1;
            end
            #1;
            if (busy) $fatal(1, "FPU operation timed out");
            if (rm_trap) $fatal(1, "unexpected rounding-mode trap");
            if (check_fp && fp_result != expected_fp)
                $fatal(1, "FP result mismatch: got %h expected %h", fp_result, expected_fp);
            if (check_int && int_result != expected_int)
                $fatal(1, "integer result mismatch: got %h expected %h", int_result, expected_int);
            if (check_csr && (!fcsr_write || fcsr_value != expected_csr))
                $fatal(1, "FCSR write mismatch: got %h expected %h", fcsr_value, expected_csr);
            if (check_flags && fflags != expected_flags)
                $fatal(1, "fflags mismatch: got %h expected %h", fflags, expected_flags);
            if (fcsr_write) fcsr = fcsr_value;
            else fcsr[4:0] = fflags;
            @(negedge clk); advance = 1'b1;
            @(posedge clk); #1;
            advance = 1'b0; valid = 1'b0;
        end
    endtask

    initial begin
        repeat (3) @(posedge clk);
        rst = 1'b0;

        // fmv.w.x f1,x6 and fmv.x.w x7,f1.
        run_op({7'b1111000, 5'd0, 5'd6, 3'b000, 5'd1, 7'b1010011},
               32'b0, 32'b0, 32'b0, 32'hbf800000, 1'b1, 1'b0,
               32'hbf800000, 32'b0, 1'b0, 8'b0, 1'b0, 5'b0);
        run_op({7'b1110000, 5'd0, 5'd1, 3'b000, 5'd7, 7'b1010011},
               32'hbf800000, 32'b0, 32'b0, 32'b0, 1'b0, 1'b1,
               32'b0, 32'hbf800000, 1'b0, 8'b0, 1'b0, 5'b0);

        // fcvt.s.w f2,x5; fmadd.s f3,f4,f5,f6 = 1*2+1.
        run_op({7'b1101000, 5'd0, 5'd5, 3'b000, 5'd2, 7'b1010011},
               32'b0, 32'b0, 32'b0, 32'd5, 1'b1, 1'b0,
               32'h40a00000, 32'b0, 1'b0, 8'b0, 1'b0, 5'b0);

        // Conversion rounding, unsigned magnitude, and subnormal edge cases.
        fcsr = 8'b0;
        run_op({7'b1101000, 5'd1, 5'd5, 3'b000, 5'd2, 7'b1010011},
               32'b0, 32'b0, 32'b0, 32'hffffffff, 1'b1, 1'b0,
               32'h4f800000, 32'b0, 1'b0, 8'b0, 1'b1, 5'b00001);
        fcsr = 8'b0;
        run_op({7'b1101000, 5'd0, 5'd5, 3'b000, 5'd2, 7'b1010011},
               32'b0, 32'b0, 32'b0, 32'h7fffffff, 1'b1, 1'b0,
               32'h4f000000, 32'b0, 1'b0, 8'b0, 1'b1, 5'b00001);
        fcsr = 8'b0;
        run_op({7'b1100000, 5'd0, 5'd5, 3'b000, 5'd2, 7'b1010011},
               32'h3fc00000, 32'b0, 32'b0, 32'b0, 1'b0, 1'b1,
               32'b0, 32'd2, 1'b0, 8'b0, 1'b1, 5'b00001);
        fcsr = 8'b0;
        run_op({7'b1100000, 5'd1, 5'd5, 3'b000, 5'd2, 7'b1010011},
               32'hbf800000, 32'b0, 32'b0, 32'b0, 1'b0, 1'b1,
               32'b0, 32'b0, 1'b0, 8'b0, 1'b1, 5'b10000);
        fcsr = 8'b0;
        run_op({7'b1100000, 5'd0, 5'd5, 3'b000, 5'd2, 7'b1010011},
               32'h00000001, 32'b0, 32'b0, 32'b0, 1'b0, 1'b1,
               32'b0, 32'b0, 1'b0, 8'b0, 1'b1, 5'b00001);

        fcsr = 8'b0;
        run_op({5'd6, 2'b00, 5'd5, 5'd4, 3'b000, 5'd3, 7'b1000011},
               32'h3f800000, 32'h40000000, 32'h3f800000, 32'b0,
               1'b1, 1'b0, 32'h40400000, 32'b0, 1'b0, 8'b0, 1'b0, 5'b0);

        // fdiv.s f8,f4,f5; fsqrt.s f9,f10; divide by zero accrues DZ.
        run_op({7'b0001100, 5'd5, 5'd4, 3'b000, 5'd8, 7'b1010011},
               32'h3f800000, 32'h40000000, 32'b0, 32'b0,
               1'b1, 1'b0, 32'h3f000000, 32'b0, 1'b0, 8'b0, 1'b0, 5'b0);
        run_op({7'b0101100, 5'd0, 5'd10, 3'b000, 5'd9, 7'b1010011},
               32'h40800000, 32'b0, 32'b0, 32'b0,
               1'b1, 1'b0, 32'h40000000, 32'b0, 1'b0, 8'b0, 1'b0, 5'b0);
        run_op({7'b0001100, 5'd5, 5'd4, 3'b000, 5'd11, 7'b1010011},
               32'h3f800000, 32'b0, 32'b0, 32'b0,
               1'b1, 1'b0, 32'h7f800000, 32'b0, 1'b0, 8'b0, 1'b1, 5'b01000);

        // csrrw x12,frm,x13 updates the single external architectural fcsr.
        run_op({12'h002, 5'd13, 3'b001, 5'd12, 7'b1110011},
               32'b0, 32'b0, 32'b0, 32'd3, 1'b0, 1'b1,
               32'b0, 32'b0, 1'b1, 8'h68, 1'b0, 5'b0);
        $display("PASS: FP moves, conversion edges, fused, divide/sqrt, and shared FCSR");
        $finish;
    end
endmodule

`default_nettype wire
