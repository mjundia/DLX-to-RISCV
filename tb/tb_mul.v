//==============================================================================
// tb_mul.v  --  Testbench for mul.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Checks the low 32 bits of the product (negative numbers, overflow, all
// ones, zero), 2000 random pairs, and that p changes only on the clock edge.
//==============================================================================

`timescale 1ns / 1ps

module tb_mul;

    reg         clk = 1'b0;
    reg  [31:0] a = 32'd0, b = 32'd0;
    wire [31:0] p;

    integer errors = 0, checks = 0, i;
    reg [31:0] before, x, y;

    always #5 clk = ~clk;

    mul dut(.clk(clk), .a(a), .b(b), .p(p));

    // set operands at negedge, p must not change before the next posedge
    task run;
        input [8*24:1] name;
        input [31:0]   xa, xb, exp;
        begin
            @(negedge clk);
            before = p;
            a = xa; b = xb;
            #1;
            checks = checks + 1;
            if (p !== before) begin
                errors = errors + 1;
                $display("  FAIL %0s: p changed before the clock (%h -> %h)", name, before, p);
            end
            @(posedge clk); #1;
            checks = checks + 1;
            if (p !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %h * %h -> %h expected %h", name, xa, xb, p, exp);
            end
        end
    endtask

    initial begin
        $display("=== tb_mul ===");
        @(posedge clk); #1;

        run("basic",        32'd3,        32'd4,        32'd12);
        run("negative",     32'hFFFFFFFD, 32'd4,        32'hFFFFFFF4);   // -3*4 = -12
        run("neg * neg",    32'hFFFFFFFD, 32'hFFFFFFFC, 32'd12);         // -3*-4 = 12
        run("overflow",     32'h00010000, 32'h00010000, 32'd0);          // 2^32
        run("all ones",     32'hFFFFFFFF, 32'hFFFFFFFF, 32'd1);          // -1*-1
        run("by zero",      32'hDEADBEEF, 32'd0,        32'd0);
        run("big",          32'h12345678, 32'h9ABCDEF0, 32'h242D2080);
        run("min int * -1", 32'h80000000, 32'hFFFFFFFF, 32'h80000000);

        for (i = 0; i < 2000; i = i + 1) begin
            x = $random; y = $random;
            run("random", x, y, x * y);
        end

        $display("--- tb_mul: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_mul PASSED ***");
        else             $display("*** tb_mul FAILED ***");
        $finish;
    end

endmodule
