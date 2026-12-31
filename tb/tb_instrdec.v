//==============================================================================
// tb_instrdec.v  --  Testbench for instrdec.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Checks one D signal and the right immsrc for each legal instruction,
// the 0x0B split (000 halt, 010/101/110 compare-immediates, rest illegal)
// and that illegal is set only when no D signal is.
//==============================================================================

`timescale 1ns / 1ps

module tb_instrdec;

    reg  [6:0] opcode;
    reg  [2:0] funct3;
    wire d1,d2,d3,d4,d5,d6,d7,d8,d9,d10,d11, illegal;
    wire [2:0] immsrc;

    integer errors = 0, checks = 0;
    integer i, j, n;

    wire [10:0] dvec = {d11,d10,d9,d8,d7,d6,d5,d4,d3,d2,d1};

    instrdec dut(.opcode(opcode), .funct3(funct3),
                 .d1(d1),.d2(d2),.d3(d3),.d4(d4),.d5(d5),.d6(d6),
                 .d7(d7),.d8(d8),.d9(d9),.d10(d10),.d11(d11),
                 .immsrc(immsrc), .illegal(illegal));

    // only D[bitpos] set (1..11), immsrc as expected, illegal low
    task expect_one;
        input [8*20:1] name;
        input [6:0]    op;
        input [2:0]    f3;
        input integer  bitpos;
        input [2:0]    exp_imm;
        begin
            opcode = op; funct3 = f3; #1;
            checks = checks + 1;
            if (dvec !== (11'd1 << (bitpos-1))) begin
                errors = errors + 1;
                $display("  FAIL %0s: dvec=%b expected only D%0d", name, dvec, bitpos);
            end
            checks = checks + 1;
            if (immsrc !== exp_imm) begin
                errors = errors + 1;
                $display("  FAIL %0s: immsrc=%b expected %b", name, immsrc, exp_imm);
            end
            checks = checks + 1;
            if (illegal !== 1'b0) begin
                errors = errors + 1;
                $display("  FAIL %0s: illegal asserted on a legal encoding", name);
            end
        end
    endtask

    task expect_illegal;
        input [8*20:1] name;
        input [6:0]    op;
        input [2:0]    f3;
        begin
            opcode = op; funct3 = f3; #1;
            checks = checks + 1;
            if (illegal !== 1'b1 || dvec !== 11'd0) begin
                errors = errors + 1;
                $display("  FAIL %0s: expected illegal, dvec=%b illegal=%b",
                         name, dvec, illegal);
            end
        end
    endtask

    initial begin
        $display("=== tb_instrdec ===");

        expect_one("R-type",   7'h33, 3'b000, 1,  3'b000);
        expect_one("R-type f3",7'h33, 3'b111, 1,  3'b000);
        expect_one("I-type",   7'h13, 3'b000, 2,  3'b000);
        expect_one("slli",     7'h13, 3'b001, 2,  3'b000);
        expect_one("lw",       7'h03, 3'b010, 4,  3'b000);
        expect_one("sw",       7'h23, 3'b010, 5,  3'b001);
        expect_one("branch",   7'h63, 3'b000, 6,  3'b010);
        expect_one("branch bge",7'h63,3'b101, 6,  3'b010);
        expect_one("jal",      7'h6F, 3'b000, 7,  3'b011);
        expect_one("jr",       7'h67, 3'b000, 8,  3'b000);
        expect_one("lui",      7'h37, 3'b000, 9,  3'b100);
        expect_one("auipc",    7'h17, 3'b000, 10, 3'b100);

        //---- 0x0B: compare-immediates and halt
        expect_one("seqi",     7'h0B, 3'b010, 3,  3'b000);
        expect_one("snei",     7'h0B, 3'b101, 3,  3'b000);
        expect_one("slei",     7'h0B, 3'b110, 3,  3'b000);
        expect_one("halt",     7'h0B, 3'b000, 11, 3'b000);

        //---- other funct3 values on 0x0B are illegal
        expect_illegal("0x0B f3=001", 7'h0B, 3'b001);
        expect_illegal("0x0B f3=011", 7'h0B, 3'b011);
        expect_illegal("0x0B f3=100", 7'h0B, 3'b100);
        expect_illegal("0x0B f3=111", 7'h0B, 3'b111);

        //---- unknown opcodes
        expect_illegal("opcode 0x00", 7'h00, 3'b000);
        expect_illegal("opcode 0x7F", 7'h7F, 3'b000);
        expect_illegal("opcode 0x2F", 7'h2F, 3'b000);

        //---- every opcode / funct3: at most one D signal, illegal if none
        for (i = 0; i < 128; i = i + 1) begin
            for (j = 0; j < 8; j = j + 1) begin
                opcode = i[6:0]; funct3 = j[2:0]; #1;
                n = 0;
                if (d1) n=n+1; if (d2) n=n+1; if (d3)  n=n+1; if (d4) n=n+1;
                if (d5) n=n+1; if (d6) n=n+1; if (d7)  n=n+1; if (d8) n=n+1;
                if (d9) n=n+1; if (d10)n=n+1; if (d11) n=n+1;
                checks = checks + 1;
                if (n > 1) begin
                    errors = errors + 1;
                    $display("  FAIL op=%h f3=%b asserts %0d D signals", i[6:0], j[2:0], n);
                end
                checks = checks + 1;
                if ((n == 0) !== (illegal === 1'b1)) begin
                    errors = errors + 1;
                    $display("  FAIL op=%h f3=%b: n=%0d but illegal=%b",
                             i[6:0], j[2:0], n, illegal);
                end
            end
        end

        $display("--- tb_instrdec: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_instrdec PASSED ***");
        else             $display("*** tb_instrdec FAILED ***");
        $finish;
    end

endmodule
