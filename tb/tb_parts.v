//==============================================================================
// tb_parts.v  --  Testbench for parts.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Checks flopr and flopenr (load, enable, reset over enable, synchronous
// reset) and every select value of mux2, mux3 and mux4.
//==============================================================================

`timescale 1ns / 1ps

module tb_parts;

    reg         clk = 1'b0;
    reg         reset, en;
    reg  [31:0] d;
    wire [31:0] q_r, q_er;

    reg  [31:0] a0, a1, a2, a3;
    reg  [1:0]  s2;
    reg         s1;
    wire [31:0] y2, y3, y4;

    integer errors = 0;
    integer checks = 0;

    always #5 clk = ~clk;

    flopr   #(32) u_flopr  (.clk(clk), .reset(reset), .d(d), .q(q_r));
    flopenr #(32) u_flopenr(.clk(clk), .reset(reset), .en(en), .d(d), .q(q_er));

    mux2 #(32) u_mux2(.d0(a0), .d1(a1), .s(s1), .y(y2));
    mux3 #(32) u_mux3(.d0(a0), .d1(a1), .d2(a2), .s(s2), .y(y3));
    mux4 #(32) u_mux4(.d0(a0), .d1(a1), .d2(a2), .d3(a3), .s(s2), .y(y4));

    task chk;
        input [8*30:1] name;
        input [31:0]   got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL  %0s -> %h  expected %h", name, got, exp);
            end
        end
    endtask

    initial begin
        $display("=== tb_parts ===");
        reset = 1'b1; en = 1'b0; d = 32'd0;
        a0 = 32'h0000_0000; a1 = 32'h1111_1111;
        a2 = 32'h2222_2222; a3 = 32'h3333_3333;
        s1 = 1'b0; s2 = 2'b00;

        //---- reset
        @(negedge clk); @(negedge clk);
        chk("flopr after reset",   q_r,  32'd0);
        chk("flopenr after reset", q_er, 32'd0);

        //---- load with reset released
        reset = 1'b0; en = 1'b1; d = 32'hCAFEBABE;
        @(negedge clk);
        chk("flopr loads",   q_r,  32'hCAFEBABE);
        chk("flopenr loads", q_er, 32'hCAFEBABE);

        //---- enable low holds, flopr still loads
        en = 1'b0; d = 32'h0BADF00D;
        @(negedge clk);
        chk("flopenr holds", q_er, 32'hCAFEBABE);
        chk("flopr ignores en", q_r, 32'h0BADF00D);

        //---- reset wins over enable
        reset = 1'b1; en = 1'b1; d = 32'hFFFFFFFF;
        @(negedge clk);
        chk("reset beats enable", q_er, 32'd0);
        chk("flopr reset",        q_r,  32'd0);
        reset = 1'b0;

        //---- reset is synchronous: q clears only on the clock edge
        d = 32'h5A5A5A5A; en = 1'b1; reset = 1'b0;
        @(negedge clk);
        chk("preload before sync test", q_r, 32'h5A5A5A5A);

        reset = 1'b1; #1;                       // assert between edges
        chk("flopr holds before edge",   q_r,  32'h5A5A5A5A);
        chk("flopenr holds before edge", q_er, 32'h5A5A5A5A);

        @(posedge clk); #1;                     // clock edge
        chk("flopr clears on edge",   q_r,  32'd0);
        chk("flopenr clears on edge", q_er, 32'd0);
        reset = 1'b0;

        //---- muxes
        s1 = 1'b0; #1; chk("mux2 s=0", y2, a0);
        s1 = 1'b1; #1; chk("mux2 s=1", y2, a1);

        s2 = 2'b00; #1; chk("mux3 s=00", y3, a0);
        s2 = 2'b01; #1; chk("mux3 s=01", y3, a1);
        s2 = 2'b10; #1; chk("mux3 s=10", y3, a2);
        s2 = 2'b11; #1; chk("mux3 s=11 unused", y3, 32'd0);

        s2 = 2'b00; #1; chk("mux4 s=00", y4, a0);
        s2 = 2'b01; #1; chk("mux4 s=01", y4, a1);
        s2 = 2'b10; #1; chk("mux4 s=10", y4, a2);
        s2 = 2'b11; #1; chk("mux4 s=11", y4, a3);

        $display("--- tb_parts: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_parts PASSED ***");
        else             $display("*** tb_parts FAILED ***");
        $finish;
    end

endmodule
