//==============================================================================
// tb_alu.v  --  Testbench for alu.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Checks every ALU operation, signed compares with negative numbers,
// shift amounts above 31, the unused codes and the zero flag.
// Code 1000 (mul) gives 0 here, mul is tested in tb_mul.
//==============================================================================

`timescale 1ns / 1ps

module tb_alu;

    reg  [31:0] a, b;
    reg  [3:0]  ctl;
    wire [31:0] result;
    wire        zero;

    integer errors = 0;
    integer checks = 0;

    alu dut(.a(a), .b(b), .alucontrol(ctl), .result(result), .zero(zero));

    //--------------------------------------------------------------- helper
    task run;
        input [8*22:1] name;
        input [3:0]    c;
        input [31:0]   x, y, exp;
        begin
            ctl = c; a = x; b = y;
            #1;
            checks = checks + 1;
            if (result !== exp) begin
                errors = errors + 1;
                $display("  FAIL  %0s  ctl=%b a=%h b=%h -> %h  expected %h",
                         name, c, x, y, result, exp);
            end
        end
    endtask

    task run_zero;
        input [8*22:1] name;
        input [3:0]    c;
        input [31:0]   x, y;
        input          expz;
        begin
            ctl = c; a = x; b = y;
            #1;
            checks = checks + 1;
            if (zero !== expz) begin
                errors = errors + 1;
                $display("  FAIL  %0s  zero=%b expected %b (result=%h)",
                         name, zero, expz, result);
            end
        end
    endtask

    //----------------------------------------------------------------- test
    initial begin
        $display("=== tb_alu ===");

        // ---- 0000 add
        run("add basic",      4'b0000, 32'd5,        32'd3,        32'd8);
        run("add negative",   4'b0000, 32'hFFFFFFFF, 32'd1,        32'd0);
        run("add wraparound", 4'b0000, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'hFFFFFFFE);

        // ---- 0001 sub
        run("sub basic",      4'b0001, 32'd10,       32'd4,        32'd6);
        run("sub negative",   4'b0001, 32'd4,        32'd10,       32'hFFFFFFFA);
        run("sub equal",      4'b0001, 32'd7,        32'd7,        32'd0);

        // ---- 0010 / 0011 / 0100  logic
        run("and",            4'b0010, 32'hF0F0FF00, 32'h0FF0F0F0, 32'h00F0F000);
        run("or",             4'b0011, 32'hF0F0FF00, 32'h0FF0F0F0, 32'hFFF0FFF0);
        run("xor",            4'b0100, 32'hF0F0FF00, 32'h0FF0F0F0, 32'hFF000FF0);

        // ---- 0101 slt  (signed)
        run("slt 3<5",        4'b0101, 32'd3,        32'd5,        32'd1);
        run("slt 5<3",        4'b0101, 32'd5,        32'd3,        32'd0);
        run("slt -1<1",       4'b0101, 32'hFFFFFFFF, 32'd1,        32'd1);
        run("slt 1<-1",       4'b0101, 32'd1,        32'hFFFFFFFF, 32'd0);
        run("slt -5<-3",      4'b0101, 32'hFFFFFFFB, 32'hFFFFFFFD, 32'd1);
        run("slt equal",      4'b0101, 32'd7,        32'd7,        32'd0);

        // ---- 0110 sll  (uses b[4:0])
        run("sll by 1",       4'b0110, 32'h00000001, 32'd1,        32'h00000002);
        run("sll by 31",      4'b0110, 32'h00000001, 32'd31,       32'h80000000);
        run("sll by 0",       4'b0110, 32'hDEADBEEF, 32'd0,        32'hDEADBEEF);
        run("sll amt mod 32", 4'b0110, 32'h00000001, 32'd33,       32'h00000002);

        // ---- 0111 srl  (logical)
        run("srl by 4",       4'b0111, 32'h80000000, 32'd4,        32'h08000000);
        run("srl neg logical",4'b0111, 32'hFFFFFFFF, 32'd28,       32'h0000000F);
        run("srl amt mod 32", 4'b0111, 32'h00000002, 32'd33,       32'h00000001);

        // ---- 1000 mul  (done in mul.v, ALU gives 0)
        run("mul code -> 0",  4'b1000, 32'd3,        32'd4,        32'd0);
        run("mul code neg",   4'b1000, 32'hFFFFFFFD, 32'd4,        32'd0);
        run("mul code ones",  4'b1000, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'd0);
        run_zero("mul code zero flag", 4'b1000, 32'd3, 32'd4, 1'b1);

        // ---- 1001 passB  (lui)
        run("passB",          4'b1001, 32'hAAAAAAAA, 32'h12345000, 32'h12345000);

        // ---- 1010 seq / 1011 sne
        run("seq true",       4'b1010, 32'd42,       32'd42,       32'd1);
        run("seq false",      4'b1010, 32'd42,       32'd43,       32'd0);
        run("sne true",       4'b1011, 32'd42,       32'd43,       32'd1);
        run("sne false",      4'b1011, 32'd42,       32'd42,       32'd0);

        // ---- 1100 sle  (signed)
        run("sle less",       4'b1100, 32'd3,        32'd5,        32'd1);
        run("sle equal",      4'b1100, 32'd5,        32'd5,        32'd1);
        run("sle greater",    4'b1100, 32'd7,        32'd5,        32'd0);
        run("sle -5<=-5",     4'b1100, 32'hFFFFFFFB, 32'hFFFFFFFB, 32'd1);
        run("sle 5<=-5",      4'b1100, 32'd5,        32'hFFFFFFFB, 32'd0);
        run("sle -5<=5",      4'b1100, 32'hFFFFFFFB, 32'd5,        32'd1);

        // ---- 1101 passA  (jr)
        run("passA",          4'b1101, 32'h00001234, 32'hAAAAAAAA, 32'h00001234);

        // ---- unused codes
        run("unused 1110",    4'b1110, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'd0);
        run("unused 1111",    4'b1111, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'd0);

        // ---- zero flag (used by beq / bne)
        run_zero("zero beq taken",     4'b0001, 32'd9,  32'd9,  1'b1);
        run_zero("zero beq not taken", 4'b0001, 32'd9,  32'd8,  1'b0);
        run_zero("zero on add to 0",   4'b0000, 32'hFFFFFFFF, 32'd1, 1'b1);
        run_zero("zero on slt false",  4'b0101, 32'd5,  32'd3,  1'b1);

        //------------------------------------------------------------ report
        $display("--- tb_alu: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_alu PASSED ***");
        else             $display("*** tb_alu FAILED ***");
        $finish;
    end

endmodule
