//==============================================================================
// tb_aludec.v  --  Testbench for aludec.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Checks alucontrol for every aluop and instruction.  Trap A: funct7 is
// ignored except for opcode 0x33.  Trap B: funct3 values shared by 0x13
// and 0x0B are split by opcode.
//==============================================================================

`timescale 1ns / 1ps

module tb_aludec;

    reg  [1:0] aluop;
    reg  [6:0] opcode, funct7;
    reg  [2:0] funct3;
    wire [3:0] alucontrol;

    integer errors = 0, checks = 0;
    integer i;

    localparam ADD=4'b0000, SUB=4'b0001, AND=4'b0010, OR =4'b0011,
               XOR=4'b0100, SLT=4'b0101, SLL=4'b0110, SRL=4'b0111,
               MUL=4'b1000, PSB=4'b1001, SEQ=4'b1010, SNE=4'b1011,
               SLE=4'b1100, PSA=4'b1101;

    aludec dut(.aluop(aluop), .opcode(opcode), .funct3(funct3),
               .funct7(funct7), .alucontrol(alucontrol));

    task chk;
        input [8*26:1] name;
        input [1:0]    op;
        input [6:0]    oc;
        input [2:0]    f3;
        input [6:0]    f7;
        input [3:0]    exp;
        begin
            aluop = op; opcode = oc; funct3 = f3; funct7 = f7; #1;
            checks = checks + 1;
            if (alucontrol !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: aluop=%b op=%h f3=%b f7=%b -> %b expected %b",
                         name, op, oc, f3, f7, alucontrol, exp);
            end
        end
    endtask

    initial begin
        $display("=== tb_aludec ===");

        //---------------------------------------------- aluop 00 : force add
        chk("aluop00 fetch",  2'b00, 7'h33, 3'b111, 7'b0100000, ADD);
        chk("aluop00 adr",    2'b00, 7'h23, 3'b010, 7'b1111111, ADD);

        //---------------------------------------------- aluop 11 : force passA
        chk("aluop11 jr",     2'b11, 7'h67, 3'b000, 7'b0000000, PSA);

        //---------------------------------------------- aluop 01 : branches
        chk("beq -> sub",     2'b01, 7'h63, 3'b000, 7'b0000000, SUB);
        chk("bne -> sub",     2'b01, 7'h63, 3'b001, 7'b0000000, SUB);
        chk("blt -> slt",     2'b01, 7'h63, 3'b100, 7'b0000000, SLT);
        chk("bge -> slt",     2'b01, 7'h63, 3'b101, 7'b0000000, SLT);

        //---------------------------------------------- R-type (0x33)
        chk("add",  2'b10, 7'h33, 3'b000, 7'b0000000, ADD);
        chk("sub",  2'b10, 7'h33, 3'b000, 7'b0100000, SUB);
        chk("mul",  2'b10, 7'h33, 3'b000, 7'b0000001, MUL);
        chk("and",  2'b10, 7'h33, 3'b111, 7'b0000000, AND);
        chk("or",   2'b10, 7'h33, 3'b110, 7'b0000000, OR );
        chk("xor",  2'b10, 7'h33, 3'b100, 7'b0000000, XOR);
        chk("slt",  2'b10, 7'h33, 3'b010, 7'b0000000, SLT);

        //---------------------------------------------- I-type (0x13)
        chk("addi", 2'b10, 7'h13, 3'b000, 7'b0000000, ADD);
        chk("andi", 2'b10, 7'h13, 3'b111, 7'b0000000, AND);
        chk("ori",  2'b10, 7'h13, 3'b110, 7'b0000000, OR );
        chk("xori", 2'b10, 7'h13, 3'b100, 7'b0000000, XOR);
        chk("slti", 2'b10, 7'h13, 3'b010, 7'b0000000, SLT);
        chk("slli", 2'b10, 7'h13, 3'b001, 7'b0000000, SLL);
        chk("srli", 2'b10, 7'h13, 3'b101, 7'b0000000, SRL);

        //---------------------------------------------- I-custom (0x0B)
        chk("seqi", 2'b10, 7'h0B, 3'b010, 7'b0000000, SEQ);
        chk("snei", 2'b10, 7'h0B, 3'b101, 7'b0000000, SNE);
        chk("slei", 2'b10, 7'h0B, 3'b110, 7'b0000000, SLE);

        //---------------------------------------------- U-type
        chk("lui -> passB", 2'b10, 7'h37, 3'b000, 7'b0000000, PSB);
        chk("auipc -> add", 2'b10, 7'h17, 3'b000, 7'b0000000, ADD);

        //---------------------------------------------- trap A: funct7 ignored
        // (addi with some immediates has the sub or mul funct7 bits)
        chk("TRAP A addi f7=sub", 2'b10, 7'h13, 3'b000, 7'b0100000, ADD);
        chk("TRAP A addi f7=mul", 2'b10, 7'h13, 3'b000, 7'b0000001, ADD);
        chk("TRAP A addi f7=all", 2'b10, 7'h13, 3'b000, 7'b1111111, ADD);

        // every funct7 value, decode must not change
        for (i = 0; i < 128; i = i + 1) begin
            chk("A sweep addi", 2'b10, 7'h13, 3'b000, i[6:0], ADD);
            chk("A sweep andi", 2'b10, 7'h13, 3'b111, i[6:0], AND);
            chk("A sweep ori",  2'b10, 7'h13, 3'b110, i[6:0], OR );
            chk("A sweep xori", 2'b10, 7'h13, 3'b100, i[6:0], XOR);
            chk("A sweep slti", 2'b10, 7'h13, 3'b010, i[6:0], SLT);
            chk("A sweep slli", 2'b10, 7'h13, 3'b001, i[6:0], SLL);
            chk("A sweep srli", 2'b10, 7'h13, 3'b101, i[6:0], SRL);
            chk("A sweep seqi", 2'b10, 7'h0B, 3'b010, i[6:0], SEQ);
            chk("A sweep snei", 2'b10, 7'h0B, 3'b101, i[6:0], SNE);
            chk("A sweep slei", 2'b10, 7'h0B, 3'b110, i[6:0], SLE);
            chk("A sweep lui",  2'b10, 7'h37, 3'b000, i[6:0], PSB);
            chk("A sweep auipc",2'b10, 7'h17, 3'b000, i[6:0], ADD);
            chk("A sweep lw",   2'b00, 7'h03, 3'b010, i[6:0], ADD);
            chk("A sweep sw",   2'b00, 7'h23, 3'b010, i[6:0], ADD);
        end

        //---------------------------------------------- trap B: 0x13 vs 0x0B
        chk("TRAP B 010: slti", 2'b10, 7'h13, 3'b010, 7'b0000000, SLT);
        chk("TRAP B 010: seqi", 2'b10, 7'h0B, 3'b010, 7'b0000000, SEQ);
        chk("TRAP B 101: srli", 2'b10, 7'h13, 3'b101, 7'b0000000, SRL);
        chk("TRAP B 101: snei", 2'b10, 7'h0B, 3'b101, 7'b0000000, SNE);
        chk("TRAP B 110: ori",  2'b10, 7'h13, 3'b110, 7'b0000000, OR );
        chk("TRAP B 110: slei", 2'b10, 7'h0B, 3'b110, 7'b0000000, SLE);

        $display("--- tb_aludec: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_aludec PASSED ***");
        else             $display("*** tb_aludec FAILED ***");
        $finish;
    end

endmodule
