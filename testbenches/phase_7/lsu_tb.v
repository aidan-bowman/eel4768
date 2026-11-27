`timescale 1ns/1ps
module lsu_tb;
    reg  i_clk;
    reg  i_rst;
    reg  i_issue;
    wire  o_full;
    reg  i_load;
    reg  i_store;
    reg  i_unsigned;
    reg [1:0] i_size;
    reg [2:0] i_tag;
    reg [4:0] i_rd;
    reg [31:0] i_pc;
    reg [31:0] i_addr;
    reg [31:0] i_store_data;
    reg [3:0] i_mask;
    reg  i_misaligned;
    reg  i_cdb_valid;
    reg [2:0] i_cdb_tag;
    reg [31:0] i_cdb_value;
    wire  o_load_valid;
    wire [2:0] o_load_tag;
    wire [4:0] o_load_rd;
    wire [31:0] o_load_pc;
    wire [31:0] o_load_value;
    wire  o_store_valid;
    wire [2:0] o_store_tag;
    wire [31:0] o_store_addr;
    wire [31:0] o_store_data;
    wire [3:0] o_store_mask;
    reg  i_store_commit;
    reg  i_cache_stall;
    reg  i_load_grant;
    reg [31:0] i_cache_rdata;
    wire  o_cache_ren;
    wire  o_cache_wen;
    wire [31:0] o_cache_addr;
    wire [3:0] o_cache_mask;
    wire [31:0] o_cache_wdata;
    wire  o_misaligned_trap;
    lsu dut (
        .i_clk(i_clk),
        .i_rst(i_rst),
        .i_issue(i_issue),
        .o_full(o_full),
        .i_load(i_load),
        .i_store(i_store),
        .i_unsigned(i_unsigned),
        .i_size(i_size),
        .i_tag(i_tag),
        .i_rd(i_rd),
        .i_pc(i_pc),
        .i_addr(i_addr),
        .i_store_data(i_store_data),
        .i_mask(i_mask),
        .i_misaligned(i_misaligned),
        .i_cdb_valid(i_cdb_valid),
        .i_cdb_tag(i_cdb_tag),
        .i_cdb_value(i_cdb_value),
        .o_load_valid(o_load_valid),
        .o_load_tag(o_load_tag),
        .o_load_rd(o_load_rd),
        .o_load_pc(o_load_pc),
        .o_load_value(o_load_value),
        .o_store_valid(o_store_valid),
        .o_store_tag(o_store_tag),
        .o_store_addr(o_store_addr),
        .o_store_data(o_store_data),
        .o_store_mask(o_store_mask),
        .i_store_commit(i_store_commit),
        .i_cache_stall(i_cache_stall),
        .i_load_grant(i_load_grant),
        .i_cache_rdata(i_cache_rdata),
        .o_cache_ren(o_cache_ren),
        .o_cache_wen(o_cache_wen),
        .o_cache_addr(o_cache_addr),
        .o_cache_mask(o_cache_mask),
        .o_cache_wdata(o_cache_wdata),
        .o_misaligned_trap(o_misaligned_trap)
    );
    task tick;
        begin
            #1; i_clk=1; #1; i_clk=0; #1;
        end
    endtask

    task enqueue;
        input load_op;
        input store_op;
        input unsigned_op;
        input [1:0] access_size;
        input [2:0] rob_tag;
        input [31:0] address;
        input [31:0] store_value;
        input [3:0] byte_mask;
        input bad_alignment;
        begin
            i_issue=1; i_load=load_op; i_store=store_op;
            i_unsigned=unsigned_op; i_size=access_size; i_tag=rob_tag;
            i_rd=rob_tag + 5'd8; i_pc=32'h80 + {26'b0,rob_tag,3'b0};
            i_addr=address; i_store_data=store_value; i_mask=byte_mask;
            i_misaligned=bad_alignment;
            tick;
            i_issue=0; i_load=0; i_store=0; i_misaligned=0;
            #1;
        end
    endtask

    task grant_load;
        begin i_load_grant=1; tick; i_load_grant=0; #1; end
    endtask

    initial begin
        i_clk = 0;
        i_rst = 0;
        i_issue = 0;
        i_load = 0;
        i_store = 0;
        i_unsigned = 0;
        i_size = 0;
        i_tag = 0;
        i_rd = 0;
        i_pc = 0;
        i_addr = 0;
        i_store_data = 0;
        i_mask = 0;
        i_misaligned = 0;
        i_cdb_valid = 0;
        i_cdb_tag = 0;
        i_cdb_value = 0;
        i_store_commit = 0;
        i_cache_stall = 0;
        i_load_grant = 0;
        i_cache_rdata = 0;
        i_clk=0; i_rst=1; tick; i_rst=0; #1;
        i_cache_rdata=32'h80ff7f01;

        // Little-endian byte lanes: 01, 7f, ff, 80. Signed extension is
        // determined by the selected byte's bit 7, not by the word's sign.
        enqueue(1,0,0,0,0,32'h1000,0,4'b0001,0);
        if (!o_cache_ren || !o_load_valid || o_load_tag!==0 ||
            o_load_rd!==8 || o_load_pc!==32'h80 || o_load_value!==32'h00000001)
            $fatal(1,"LB lane 0 mismatch");
        grant_load;
        enqueue(1,0,0,0,1,32'h1001,0,4'b0010,0);
        if (o_load_value!==32'h0000007f) $fatal(1,"LB lane 1 sign extension mismatch");
        grant_load;
        enqueue(1,0,0,0,2,32'h1002,0,4'b0100,0);
        if (o_load_value!==32'hffffffff) $fatal(1,"LB lane 2 sign extension mismatch");
        grant_load;
        enqueue(1,0,0,0,3,32'h1003,0,4'b1000,0);
        if (o_load_value!==32'hffffff80) $fatal(1,"LB lane 3 sign extension mismatch");
        grant_load;
        enqueue(1,0,1,0,4,32'h1003,0,4'b1000,0);
        if (o_load_value!==32'h00000080) $fatal(1,"LBU mismatch");
        grant_load;

        // Halfword extraction and signed/unsigned extension at both offsets.
        enqueue(1,0,0,1,5,32'h1000,0,4'b0011,0);
        if (o_load_value!==32'h00007f01) $fatal(1,"LH lower half mismatch");
        grant_load;
        enqueue(1,0,0,1,6,32'h1002,0,4'b1100,0);
        if (o_load_value!==32'hffff80ff) $fatal(1,"LH upper half mismatch");
        grant_load;
        enqueue(1,0,1,1,7,32'h1002,0,4'b1100,0);
        if (o_load_value!==32'h000080ff) $fatal(1,"LHU mismatch");
        grant_load;
        enqueue(1,0,0,2,0,32'h1000,0,4'b1111,0);
        if (o_load_value!==32'h80ff7f01) $fatal(1,"LW mismatch");
        grant_load;

        // A stalled cache suppresses completion but preserves the request.
        enqueue(1,0,0,0,1,32'h1002,0,4'b0100,0);
        i_cache_stall=1; #1;
        if (!o_cache_ren || o_load_valid) $fatal(1,"cache stall handshake mismatch");
        i_cache_stall=0; #1;
        if (!o_load_valid || o_load_value!==32'hffffffff) $fatal(1,"load did not resume after stall");
        grant_load;
        if (o_load_valid || o_cache_ren) $fatal(1,"granted load was not removed");

        // Store data and byte enables remain at the queue head until commit.
        enqueue(0,1,0,2,2,32'h1005,32'h12345678,4'b1111,0);
        if (!o_store_valid || o_store_tag!==2 || o_store_addr!==32'h1005 ||
            o_store_data!==32'h12345678 || o_store_mask!==4'b1111 || o_cache_wen)
            $fatal(1,"store queue payload mismatch");
        i_store_commit=1; i_cache_stall=1; #1;
        if (!o_cache_wen) $fatal(1,"committed store request not presented to cache");
        tick;
        if (!o_store_valid) $fatal(1,"stalled store was removed");
        i_cache_stall=0; tick; i_store_commit=0; #1;
        if (o_store_valid || o_cache_wen) $fatal(1,"committed store was not removed");

        // Misaligned head requests report a trap and leave the queue.
        enqueue(1,0,0,1,3,32'h1001,0,4'b0011,1);
        if (!o_misaligned_trap || o_cache_ren || o_load_valid)
            $fatal(1,"misaligned request handling mismatch");
        tick;
        if (o_misaligned_trap) $fatal(1,"misaligned request did not leave queue");

        // Fill all eight entries, reject a ninth enqueue, then drain in order.
        enqueue(1,0,0,2,0,32'h1000,0,4'b1111,0);
        enqueue(1,0,0,2,1,32'h1004,0,4'b1111,0);
        enqueue(1,0,0,2,2,32'h1008,0,4'b1111,0);
        enqueue(1,0,0,2,3,32'h100c,0,4'b1111,0);
        enqueue(1,0,0,2,4,32'h1010,0,4'b1111,0);
        enqueue(1,0,0,2,5,32'h1014,0,4'b1111,0);
        enqueue(1,0,0,2,6,32'h1018,0,4'b1111,0);
        enqueue(1,0,0,2,7,32'h101c,0,4'b1111,0);
        if (!o_full) $fatal(1,"queue did not report full at eight entries");
        enqueue(1,0,0,2,0,32'h1020,0,4'b1111,0);
        if (o_load_tag!==0 || o_load_pc!==32'h80) $fatal(1,"full queue overwrote head entry");
        grant_load;
        if (o_load_tag!==1 || o_full) $fatal(1,"queue order/count changed after dequeue");
        grant_load; grant_load; grant_load; grant_load; grant_load; grant_load; grant_load;
        if (o_full || o_load_valid || o_cache_ren) $fatal(1,"queue did not drain");

        // Repeated enqueue/dequeue crosses the 3-bit pointers' wrap boundary.
        enqueue(1,0,0,2,5,32'h1034,0,4'b1111,0);
        if (o_load_tag!==5) $fatal(1,"wrapped queue head mismatch");
        grant_load;
        $display("lsu_tb PASS"); $finish;
    end
endmodule
