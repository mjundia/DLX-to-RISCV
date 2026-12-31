//==============================================================================
// tb_regfile.v  --  Testbench for regfile.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Checks write and read on ports A, B and the debug port D, R0 always 0,
// no write when we3 = 0, read during write gives the old value, and
// R1..R31 holding different values.
//==============================================================================

`timescale 1ns / 1ps

module tb_regfile;

    reg         clk;
    reg         we3;
    reg  [4:0]  a1, a2, a3, ad;
    reg  [31:0] wd3;
    wire [31:0] rd1, rd2, rdd;

    integer errors = 0;
    integer checks = 0;
    integer i;

    regfile dut(.clk(clk), .we3(we3),
                .a1(a1), .a2(a2), .a3(a3), .ad(ad),
                .wd3(wd3), .rd1(rd1), .rd2(rd2), .rdd(rdd));

    // 10 ns clock
    initial clk = 1'b0;
    always #5 clk = ~clk;

    //--------------------------------------------------------------- helpers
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

    // write v to reg r, done at the next rising edge
    task wr;
        input [4:0]  r;
        input [31:0] v;
        begin
            @(negedge clk);
            a3  = r;
            wd3 = v;
            we3 = 1'b1;
            @(negedge clk);
            we3 = 1'b0;
        end
    endtask

    //------------------------------------------------------------------ test
    initial begin
        $display("=== tb_regfile ===");
        we3 = 1'b0; a1 = 5'd0; a2 = 5'd0; a3 = 5'd0; ad = 5'd0; wd3 = 32'd0;
        @(negedge clk);

        //---- 1. write, then read on ports A and B
        wr(5'd5, 32'hDEADBEEF);
        a1 = 5'd5; a2 = 5'd5; #1;
        chk("R5 via port A", rd1, 32'hDEADBEEF);
        chk("R5 via port B", rd2, 32'hDEADBEEF);

        //---- 2. two registers on the two ports
        wr(5'd17, 32'h0000CAFE);
        a1 = 5'd5; a2 = 5'd17; #1;
        chk("port A sees R5",  rd1, 32'hDEADBEEF);
        chk("port B sees R17", rd2, 32'h0000CAFE);

        //---- 3. R0 is always 0
        wr(5'd0, 32'hFFFFFFFF);
        a1 = 5'd0; a2 = 5'd0; ad = 5'd0; #1;
        chk("R0 read port A", rd1, 32'd0);
        chk("R0 read port B", rd2, 32'd0);
        chk("R0 read port D", rdd, 32'd0);

        //---- 4. no write when we3 = 0
        @(negedge clk);
        a3 = 5'd5; wd3 = 32'h11111111; we3 = 1'b0;
        @(negedge clk);
        a1 = 5'd5; #1;
        chk("no write when we3=0", rd1, 32'hDEADBEEF);

        //---- 5. debug port D
        wr(5'd31, 32'h7FFFFFFF);
        a1 = 5'd5; a2 = 5'd17; ad = 5'd31; #1;
        chk("port D sees R31",       rdd, 32'h7FFFFFFF);
        chk("port A unaffected by D", rd1, 32'hDEADBEEF);
        chk("port B unaffected by D", rd2, 32'h0000CAFE);

        //---- 6. read during write gives the old value (no bypass)
        @(negedge clk);
        a3 = 5'd5; wd3 = 32'hA5A5A5A5; we3 = 1'b1; a1 = 5'd5; #1;
        chk("read-during-write: old", rd1, 32'hDEADBEEF);
        @(negedge clk);
        we3 = 1'b0; #1;
        chk("value updated after edge", rd1, 32'hA5A5A5A5);

        //---- 7. R1..R31 hold different values
        for (i = 1; i < 32; i = i + 1)
            wr(i[4:0], 32'h1000_0000 + i);
        for (i = 1; i < 32; i = i + 1) begin
            a1 = i[4:0]; #1;
            checks = checks + 1;
            if (rd1 !== (32'h1000_0000 + i)) begin
                errors = errors + 1;
                $display("  FAIL  R%0d -> %h  expected %h",
                         i, rd1, 32'h1000_0000 + i);
            end
        end
        a1 = 5'd0; #1;
        chk("R0 still zero after fill", rd1, 32'd0);

        //------------------------------------------------------------ report
        $display("--- tb_regfile: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_regfile PASSED ***");
        else             $display("*** tb_regfile FAILED ***");
        $finish;
    end

endmodule
