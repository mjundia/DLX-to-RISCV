//==============================================================================
// tb_controller.v  --  Testbench for controller.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Walks several instructions through the controller and checks ALUControl,
// ImmSrc and the write signals in each state.  Checks all four branches
// taken and not taken, and that the decode does not change after FETCH2.
//==============================================================================

`timescale 1ns / 1ps

module tb_controller;

    reg clk = 1'b0, reset, step_en;
    reg [6:0] opcode, funct7;
    reg [2:0] funct3;
    reg zero, alu_lsb;

    // ReadData: the instruction assembled from the fields, unless overridden
    reg        rd_override = 1'b0;
    reg [31:0] rd_word     = 32'd0;
    wire [31:0] instr_next = rd_override ? rd_word
                                         : {funct7, 10'd0, funct3, 5'd0, opcode};

    wire pcwrite, irwrite, memwrite, regwrite, adrsrc;
    wire [1:0] resultsrc, alusrca, alusrcb;
    wire [2:0] immsrc;
    wire [3:0] alucontrol, state;

    integer errors = 0, checks = 0;

    localparam S_INIT=4'd0, S_FETCH1=4'd1, S_FETCH2=4'd2, S_DECODE=4'd3,
               S_EX_R=4'd4, S_EX_I=4'd5, S_WB=4'd6, S_ADR=4'd7,
               S_MEMREAD=4'd8, S_WB_L=4'd9, S_MEMWRITE=4'd10, S_BRANCH=4'd11,
               S_JAL=4'd12, S_JALWB=4'd13, S_JR=4'd14, S_HALT=4'd15;

    always #5 clk = ~clk;

    controller dut(
        .clk(clk), .reset(reset), .step_en(step_en),
        .funct3(funct3), .instr_next(instr_next),
        .zero(zero), .alu_lsb(alu_lsb),
        .pcwrite(pcwrite), .irwrite(irwrite), .memwrite(memwrite),
        .regwrite(regwrite), .adrsrc(adrsrc), .resultsrc(resultsrc),
        .alusrca(alusrca), .alusrcb(alusrcb), .immsrc(immsrc),
        .alucontrol(alucontrol), .state(state));

    task chk;
        input [8*30:1] name;
        input [31:0]   got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %h expected %h (state=%0d)", name, got, exp, state);
            end
        end
    endtask

    // reset, then step F1 -> F2 -> DECODE
    task to_decode;
        begin
            reset = 1'b1; @(negedge clk);
            reset = 1'b0; step_en = 1'b1;
            @(negedge clk);
            chk("in FETCH1", {28'd0, state}, S_FETCH1);
            chk("F1 no IRWrite", {31'd0, irwrite}, 0);
            chk("F1 no PCWrite", {31'd0, pcwrite}, 0);
            @(negedge clk);
            chk("in FETCH2", {28'd0, state}, S_FETCH2);
            chk("F2 IRWrite", {31'd0, irwrite}, 1);
            chk("F2 PCWrite", {31'd0, pcwrite}, 1);
            @(negedge clk);
            chk("in DECODE", {28'd0, state}, S_DECODE);
            chk("DEC no PCWrite", {31'd0, pcwrite}, 0);
        end
    endtask

    // one branch: check pcwrite when taken and when not taken
    task branch_case;
        input [2:0]  f3;
        input        z_taken,   l_taken;    // zero / alu_lsb for taken
        input        z_nottaken, l_nottaken;
        begin
            opcode = 7'h63; funct3 = f3; funct7 = 7'd0;
            to_decode();
            @(negedge clk);
            chk("in BRANCH", {28'd0, state}, S_BRANCH);
            zero = z_taken; alu_lsb = l_taken; #1;
            chk("branch TAKEN -> pcwrite", {31'd0, pcwrite}, 1);
            zero = z_nottaken; alu_lsb = l_nottaken; #1;
            chk("branch NOT taken -> pcwrite", {31'd0, pcwrite}, 0);
            @(negedge clk);   // leave BRANCH
        end
    endtask

    initial begin
        $display("=== tb_controller ===");
        step_en = 1'b1; reset = 1'b1;
        opcode = 7'h13; funct3 = 3'd0; funct7 = 7'd0; zero = 0; alu_lsb = 0;
        @(negedge clk);

        //================================================= add (R-type) walk
        opcode = 7'h33; funct3 = 3'b000; funct7 = 7'b0000000;
        to_decode();
        @(negedge clk);
        chk("add EX_R", {28'd0, state}, S_EX_R);
        chk("add ALUControl", {28'd0, alucontrol}, 4'b0000);
        @(negedge clk);
        chk("add WB", {28'd0, state}, S_WB);
        chk("WB RegWrite", {31'd0, regwrite}, 1);
        chk("WB no PCWrite", {31'd0, pcwrite}, 0);
        chk("add WB ResultSrc 00", {30'd0, resultsrc}, 2'b00);
        @(negedge clk);

        //================================================= mul: WB takes MulOut
        opcode = 7'h33; funct3 = 3'b000; funct7 = 7'b0000001;
        to_decode(); @(negedge clk);
        chk("mul EX_R", {28'd0, state}, S_EX_R);
        chk("mul ALUControl", {28'd0, alucontrol}, 4'b1000);
        @(negedge clk);
        chk("mul WB", {28'd0, state}, S_WB);
        chk("mul WB RegWrite", {31'd0, regwrite}, 1);
        chk("mul WB ResultSrc 11", {30'd0, resultsrc}, 2'b11);
        @(negedge clk);
        chk("mul back to FETCH1", {28'd0, state}, S_FETCH1);

        //====================== mul-like funct7 on an I-type is not a mul
        opcode = 7'h13; funct3 = 3'b000; funct7 = 7'b0000001;  // addi, imm[11:5]=1
        to_decode(); @(negedge clk); @(negedge clk);
        chk("addi imm=mul pattern WB", {28'd0, state}, S_WB);
        chk("addi WB ResultSrc 00", {30'd0, resultsrc}, 2'b00);
        @(negedge clk);

        //================================================= sub via funct7
        opcode = 7'h33; funct3 = 3'b000; funct7 = 7'b0100000;
        to_decode(); @(negedge clk);
        chk("sub ALUControl", {28'd0, alucontrol}, 4'b0001);
        @(negedge clk); @(negedge clk);

        //================================================= addi w/ sub-pattern imm
        opcode = 7'h13; funct3 = 3'b000; funct7 = 7'b0100000;  // imm[11:5]
        to_decode();
        chk("addi ImmSrc I", {29'd0, immsrc}, 3'b000);
        @(negedge clk);
        chk("addi EX_I", {28'd0, state}, S_EX_I);
        chk("addi stays add", {28'd0, alucontrol}, 4'b0000);
        @(negedge clk); @(negedge clk);

        //================================================= seqi vs slti
        opcode = 7'h0B; funct3 = 3'b010; funct7 = 7'd0;
        to_decode(); @(negedge clk);
        chk("seqi ALUControl", {28'd0, alucontrol}, 4'b1010);
        @(negedge clk); @(negedge clk);
        opcode = 7'h13; funct3 = 3'b010;
        to_decode(); @(negedge clk);
        chk("slti ALUControl", {28'd0, alucontrol}, 4'b0101);
        @(negedge clk); @(negedge clk);

        //================================================= lui / auipc steering
        opcode = 7'h37; funct3 = 3'b000;
        to_decode();
        chk("lui ImmSrc U", {29'd0, immsrc}, 3'b100);
        @(negedge clk);
        chk("lui ALUSrcA=0", {30'd0, alusrca}, 2'b11);
        chk("lui passB", {28'd0, alucontrol}, 4'b1001);
        @(negedge clk); @(negedge clk);
        opcode = 7'h17;
        to_decode(); @(negedge clk);
        chk("auipc ALUSrcA=OldPC", {30'd0, alusrca}, 2'b01);
        chk("auipc add", {28'd0, alucontrol}, 4'b0000);
        @(negedge clk); @(negedge clk);

        //================================================= lw / sw walks
        // ReadData changes after FETCH2 (here a jal); the decode must ignore it
        opcode = 7'h03; funct3 = 3'b010;
        to_decode();
        rd_override = 1'b1; rd_word = 32'h0000006F;          // jal
        #1;
        chk("lw ImmSrc I, not jal's J", {29'd0, immsrc}, 3'b000);
        @(negedge clk);
        chk("lw ADR", {28'd0, state}, S_ADR);
        chk("lw ADR add, ReadData ignored", {28'd0, alucontrol}, 4'b0000);
        chk("lw ADR ImmSrc still I", {29'd0, immsrc}, 3'b000);
        @(negedge clk);
        chk("lw MEMREAD", {28'd0, state}, S_MEMREAD);
        chk("MEMREAD AdrSrc", {31'd0, adrsrc}, 1);
        chk("MEMREAD no MemWrite", {31'd0, memwrite}, 0);
        @(negedge clk);
        chk("lw WB_L", {28'd0, state}, S_WB_L);
        chk("WB_L ResultSrc", {30'd0, resultsrc}, 2'b01);
        @(negedge clk);
        rd_override = 1'b0;
        opcode = 7'h23; funct3 = 3'b010;
        to_decode();
        chk("sw ImmSrc S", {29'd0, immsrc}, 3'b001);
        @(negedge clk); @(negedge clk);
        chk("sw MEMWRITE", {28'd0, state}, S_MEMWRITE);
        chk("MEMWRITE MemWrite", {31'd0, memwrite}, 1);
        chk("MEMWRITE no PCWrite", {31'd0, pcwrite}, 0);
        @(negedge clk);

        //================================================= branches, taken and not taken
        // beq: zero   bne: ~zero   blt: alu_lsb   bge: ~alu_lsb
        branch_case(3'b000, 1'b1, 1'b0,  1'b0, 1'b0);   // beq
        branch_case(3'b001, 1'b0, 1'b0,  1'b1, 1'b0);   // bne
        branch_case(3'b100, 1'b0, 1'b1,  1'b0, 1'b0);   // blt
        branch_case(3'b101, 1'b0, 1'b0,  1'b0, 1'b1);   // bge
        // compare op in BRANCH
        opcode = 7'h63; funct3 = 3'b000; to_decode(); @(negedge clk);
        chk("beq compare = sub", {28'd0, alucontrol}, 4'b0001);
        zero = 0; @(negedge clk);
        opcode = 7'h63; funct3 = 3'b101; to_decode(); @(negedge clk);
        chk("bge compare = slt", {28'd0, alucontrol}, 4'b0101);
        alu_lsb = 0; @(negedge clk);

        //================================================= jal / jr pcwrite
        opcode = 7'h6F; funct3 = 3'b000;
        to_decode();
        chk("jal ImmSrc J", {29'd0, immsrc}, 3'b011);
        @(negedge clk);
        chk("JAL state", {28'd0, state}, S_JAL);
        chk("JAL PCWrite", {31'd0, pcwrite}, 1);
        chk("JAL ResultSrc 00", {30'd0, resultsrc}, 2'b00);
        @(negedge clk);
        chk("JALWB state", {28'd0, state}, S_JALWB);
        chk("JALWB ResultSrc 10", {30'd0, resultsrc}, 2'b10);
        chk("JALWB RegWrite", {31'd0, regwrite}, 1);
        chk("JALWB no PCWrite", {31'd0, pcwrite}, 0);
        @(negedge clk);
        opcode = 7'h67; funct3 = 3'b000;
        to_decode(); @(negedge clk);
        chk("JR state", {28'd0, state}, S_JR);
        chk("JR PCWrite", {31'd0, pcwrite}, 1);
        chk("JR passA", {28'd0, alucontrol}, 4'b1101);
        @(negedge clk);

        //================================================= halt: no writes ever
        opcode = 7'h0B; funct3 = 3'b000; funct7 = 7'd0;
        to_decode(); @(negedge clk);
        chk("HALT state", {28'd0, state}, S_HALT);
        chk("HALT nothing", {28'd0, {pcwrite, irwrite, regwrite, memwrite}}, 0);
        @(negedge clk);
        chk("HALT sticks", {28'd0, state}, S_HALT);

        $display("--- tb_controller: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_controller PASSED ***");
        else             $display("*** tb_controller FAILED ***");
        $finish;
    end

endmodule
