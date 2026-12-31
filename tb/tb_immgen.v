//==============================================================================
// tb_immgen.v  --  Testbench for immgen.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Checks known encodings, no shift on B / J offsets (beq +4 gives 4),
// sign extension at the edges of each format, 500 random B and J round
// trips and the unused immsrc codes.
//==============================================================================

`timescale 1ns / 1ps

module tb_immgen;

    reg  [31:0] instr;
    reg  [2:0]  immsrc;
    wire [31:0] immext;

    integer errors = 0;
    integer checks = 0;
    integer i;
    integer seed = 32'd20260816;

    reg [11:0] bimm;
    reg [19:0] jimm;
    reg [31:0] word, exp;

    localparam I_TYPE = 3'b000,
               S_TYPE = 3'b001,
               B_TYPE = 3'b010,
               J_TYPE = 3'b011,
               U_TYPE = 3'b100;

    immgen dut(.instr(instr[31:7]), .immsrc(immsrc), .immext(immext));

    //--------------------------------------------------------------- helpers
    task chk;
        input [8*30:1] name;
        input [31:0]   w;
        input [2:0]    src;
        input [31:0]   e;
        begin
            instr = w; immsrc = src;
            #1;
            checks = checks + 1;
            if (immext !== e) begin
                errors = errors + 1;
                $display("  FAIL  %0s  instr=%h src=%b -> %h  expected %h",
                         name, w, src, immext, e);
            end
        end
    endtask

    // build a B-type word from a 12-bit word offset
    function [31:0] make_b;
        input [11:0] imm;
        input [4:0]  rs1;
        input [4:0]  rs2;
        input [2:0]  f3;
        begin
            make_b = {imm[11], imm[9:4], rs2, rs1, f3, imm[3:0], imm[10], 7'h63};
        end
    endfunction

    // build a J-type word from a 20-bit word offset
    function [31:0] make_j;
        input [19:0] imm;
        input [4:0]  rd;
        begin
            make_j = {imm[19], imm[9:0], imm[10], imm[18:11], rd, 7'h6F};
        end
    endfunction

    //------------------------------------------------------------------ test
    initial begin
        $display("=== tb_immgen ===");

        //---- 1. known encodings from the ISA table
        chk("addi R5,R1,10",
            32'b00000000101000001000001010010011, I_TYPE, 32'd10);
        chk("slli R5,R1,2 (shamt)",
            32'b00000000001000001001001010010011, I_TYPE, 32'd2);
        chk("lw R5,4(R1)",
            32'b00000000010000001010001010000011, I_TYPE, 32'd4);
        chk("seqi R5,R1,10",
            32'b00000000101000001010001010001011, I_TYPE, 32'd10);
        chk("jr R1 (imm=0)",
            32'b00000000000000001000000001100111, I_TYPE, 32'd0);
        chk("sw R5,8(R1)",
            32'b00000000010100001010010000100011, S_TYPE, 32'd8);
        chk("lui R5,0x12345",
            32'b00010010001101000101001010110111, U_TYPE, 32'h12345000);

        //---- 2. no shift: word-addressed, so +4 gives 4 (not 8)
        chk("beq R1,R2,+4  == 4 not 8",
            32'b00000000001000001000010001100011, B_TYPE, 32'd4);
        chk("jal R1,+4     == 4 not 8",
            32'b00000000100000000000000011101111, J_TYPE, 32'd4);

        //---- 3. sign extension at the edges
        // I: most negative / most positive 12-bit
        chk("immI = -1",    {12'hFFF, 20'b0}, I_TYPE, 32'hFFFFFFFF);
        chk("immI = -2048", {12'h800, 20'b0}, I_TYPE, 32'hFFFFF800);
        chk("immI = +2047", {12'h7FF, 20'b0}, I_TYPE, 32'h000007FF);

        // S: imm = {instr[31:25], instr[11:7]}
        chk("immS = -1",
            {7'b1111111, 5'd0, 5'd0, 3'd0, 5'b11111, 7'h23}, S_TYPE, 32'hFFFFFFFF);
        chk("immS = -2048",
            {7'b1000000, 5'd0, 5'd0, 3'd0, 5'b00000, 7'h23}, S_TYPE, 32'hFFFFF800);
        chk("immS = +2047",
            {7'b0111111, 5'd0, 5'd0, 3'd0, 5'b11111, 7'h23}, S_TYPE, 32'h000007FF);

        // U: full range
        chk("immU = 0xFFFFF", {20'hFFFFF, 12'b0}, U_TYPE, 32'hFFFFF000);
        chk("immU = 0",       {20'h00000, 12'b0}, U_TYPE, 32'h00000000);

        // B and J, built with make_b / make_j
        chk("immB = -1",    make_b(12'hFFF, 5'd1, 5'd2, 3'b000), B_TYPE, 32'hFFFFFFFF);
        chk("immB = -2048", make_b(12'h800, 5'd1, 5'd2, 3'b001), B_TYPE, 32'hFFFFF800);
        chk("immB = +2047", make_b(12'h7FF, 5'd1, 5'd2, 3'b100), B_TYPE, 32'h000007FF);
        chk("immB = -4",    make_b(12'hFFC, 5'd1, 5'd2, 3'b101), B_TYPE, 32'hFFFFFFFC);

        chk("immJ = -1",       make_j(20'hFFFFF, 5'd1), J_TYPE, 32'hFFFFFFFF);
        chk("immJ = -524288",  make_j(20'h80000, 5'd1), J_TYPE, 32'hFFF80000);
        chk("immJ = +524287",  make_j(20'h7FFFF, 5'd1), J_TYPE, 32'h0007FFFF);
        chk("immJ = -100",     make_j(20'hFFF9C, 5'd1), J_TYPE, 32'hFFFFFF9C);

        //---- 4. random round trip, B format
        for (i = 0; i < 500; i = i + 1) begin
            bimm   = $random(seed);
            word   = make_b(bimm, $random(seed), $random(seed), 3'b000);
            exp    = {{20{bimm[11]}}, bimm};
            instr  = word; immsrc = B_TYPE;
            #1;
            checks = checks + 1;
            if (immext !== exp) begin
                errors = errors + 1;
                $display("  FAIL  B round trip: imm=%h instr=%h -> %h expected %h",
                         bimm, word, immext, exp);
            end
        end

        //---- 5. random round trip, J format
        for (i = 0; i < 500; i = i + 1) begin
            jimm   = $random(seed);
            word   = make_j(jimm, $random(seed));
            exp    = {{12{jimm[19]}}, jimm};
            instr  = word; immsrc = J_TYPE;
            #1;
            checks = checks + 1;
            if (immext !== exp) begin
                errors = errors + 1;
                $display("  FAIL  J round trip: imm=%h instr=%h -> %h expected %h",
                         jimm, word, immext, exp);
            end
        end

        //---- 6. unused immsrc codes give 0
        chk("immsrc=101 unused", 32'hFFFFFFFF, 3'b101, 32'd0);
        chk("immsrc=110 unused", 32'hFFFFFFFF, 3'b110, 32'd0);
        chk("immsrc=111 unused", 32'hFFFFFFFF, 3'b111, 32'd0);

        //------------------------------------------------------------ report
        $display("--- tb_immgen: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_immgen PASSED ***");
        else             $display("*** tb_immgen FAILED ***");
        $finish;
    end

endmodule
