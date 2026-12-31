//==============================================================================
// tb_mainfsm.v  --  Testbench for mainfsm.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Walks every instruction path through the FSM and checks the state order
// and the control signals in each state.  Also checks that FETCH1 does not
// depend on the decode flags, illegal -> HALT, and the step_en pause.
//==============================================================================

`timescale 1ns / 1ps

module tb_mainfsm;

    reg clk = 1'b0, reset, step_en;
    reg d1,d2,d3,d4,d5,d6,d7,d8,d9,d10,d11, illegal, ismul;

    wire pcupdate, branch, irwrite, memwrite, regwrite, adrsrc;
    wire [1:0] resultsrc, alusrca, alusrcb, aluop;
    wire [3:0] state;

    integer errors = 0, checks = 0;

    localparam S_INIT=4'd0, S_FETCH1=4'd1, S_FETCH2=4'd2, S_DECODE=4'd3,
               S_EX_R=4'd4, S_EX_I=4'd5, S_WB=4'd6, S_ADR=4'd7,
               S_MEMREAD=4'd8, S_WB_L=4'd9, S_MEMWRITE=4'd10, S_BRANCH=4'd11,
               S_JAL=4'd12, S_JALWB=4'd13, S_JR=4'd14, S_HALT=4'd15;

    always #5 clk = ~clk;

    mainfsm dut(.clk(clk), .reset(reset), .step_en(step_en),
                .d1(d1),.d2(d2),.d3(d3),.d4(d4),.d5(d5),.d6(d6),
                .d7(d7),.d8(d8),.d9(d9),.d10(d10),.d11(d11),.illegal(illegal),
                .ismul(ismul),
                .pcupdate(pcupdate), .branch(branch), .irwrite(irwrite),
                .memwrite(memwrite), .regwrite(regwrite), .adrsrc(adrsrc),
                .resultsrc(resultsrc), .alusrca(alusrca), .alusrcb(alusrcb),
                .aluop(aluop), .state(state));

    task clear_d;
        begin
            d1=0; d2=0; d3=0; d4=0; d5=0; d6=0;
            d7=0; d8=0; d9=0; d10=0; d11=0; illegal=0; ismul=0;
        end
    endtask

    task expect_state;
        input [8*24:1] name;
        input [3:0]    exp;
        begin
            checks = checks + 1;
            if (state !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: state=%0d expected %0d", name, state, exp);
            end
        end
    endtask

    task chk2;
        input [8*26:1] name;
        input [1:0]    got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %b expected %b", name, got, exp);
            end
        end
    endtask

    task chk1;
        input [8*26:1] name;
        input          got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %b expected %b", name, got, exp);
            end
        end
    endtask

    // reset, then step to DECODE
    task to_decode;
        begin
            reset = 1'b1; @(negedge clk);
            reset = 1'b0; step_en = 1'b1;
            expect_state("after reset", S_INIT);
            @(negedge clk); expect_state("INIT->FETCH1", S_FETCH1);
            @(negedge clk); expect_state("FETCH1->FETCH2", S_FETCH2);
            @(negedge clk); expect_state("FETCH2->DECODE", S_DECODE);
        end
    endtask

    initial begin
        $display("=== tb_mainfsm ===");
        clear_d; step_en = 1'b1; reset = 1'b1;
        @(negedge clk);

        //-------------------------------------------------- FETCH1 signals
        reset = 1'b0;
        @(negedge clk);                       // now in FETCH1
        expect_state("in FETCH1", S_FETCH1);
        chk1("FETCH1 IRWrite must be 0", irwrite,  1'b0);
        chk1("FETCH1 PCUpdate must be 0", pcupdate, 1'b0);
        chk1("FETCH1 MemWrite",           memwrite, 1'b0);
        chk1("FETCH1 RegWrite",           regwrite, 1'b0);
        chk1("FETCH1 AdrSrc = PC",        adrsrc,   1'b0);

        //---- FETCH1 must not depend on the decode flags
        d1=1'b1; d4=1'b1; d7=1'b1; illegal=1'b1; ismul=1'b1; #1;
        expect_state("FETCH1 indep A: still FETCH1", S_FETCH1);
        chk1("FETCH1 indep A: IRWrite",  irwrite,  1'b0);
        chk1("FETCH1 indep A: PCUpdate", pcupdate, 1'b0);
        chk1("FETCH1 indep A: MemWrite", memwrite, 1'b0);
        chk1("FETCH1 indep A: RegWrite", regwrite, 1'b0);
        chk1("FETCH1 indep A: AdrSrc",   adrsrc,   1'b0);
        chk2("FETCH1 indep A: ALUSrcA",  alusrca,  2'b00);
        chk2("FETCH1 indep A: ALUSrcB",  alusrcb,  2'b10);
        chk2("FETCH1 indep A: ALUOp",    aluop,    2'b00);

        clear_d;
        d5=1'b1; d6=1'b1; d8=1'b1; d11=1'b1; #1;
        expect_state("FETCH1 indep B: still FETCH1", S_FETCH1);
        chk1("FETCH1 indep B: IRWrite",  irwrite,  1'b0);
        chk1("FETCH1 indep B: PCUpdate", pcupdate, 1'b0);
        chk1("FETCH1 indep B: MemWrite", memwrite, 1'b0);
        chk1("FETCH1 indep B: AdrSrc",   adrsrc,   1'b0);
        chk2("FETCH1 indep B: ALUSrcB",  alusrcb,  2'b10);
        chk2("FETCH1 indep B: ALUOp",    aluop,    2'b00);
        clear_d;

        //-------------------------------------------------- FETCH2 signals
        @(negedge clk);
        expect_state("in FETCH2", S_FETCH2);
        chk1("FETCH2 IRWrite",     irwrite,   1'b1);
        chk1("FETCH2 PCUpdate",    pcupdate,  1'b1);
        chk1("FETCH2 AdrSrc = PC", adrsrc,    1'b0);
        chk2("FETCH2 ALUSrcA=PC",  alusrca,   2'b00);
        chk2("FETCH2 ALUSrcB=1",   alusrcb,   2'b10);
        chk2("FETCH2 ResultSrc=10",resultsrc, 2'b10);
        chk2("FETCH2 ALUOp=add",   aluop,     2'b00);

        //-------------------------------------------------- DECODE signals
        @(negedge clk);
        expect_state("in DECODE", S_DECODE);
        chk2("DECODE ALUSrcA=OldPC", alusrca, 2'b01);
        chk2("DECODE ALUSrcB=Imm",   alusrcb, 2'b01);
        chk2("DECODE ALUOp=add",     aluop,   2'b00);
        chk1("DECODE no writes",     regwrite|memwrite|irwrite|pcupdate, 1'b0);

        //=============================================== R-type path
        clear_d; d1 = 1'b1; to_decode();
        @(negedge clk); expect_state("R: DECODE->EX_R", S_EX_R);
        chk2("EX_R ALUSrcA=A",  alusrca, 2'b10);
        chk2("EX_R ALUSrcB=WD", alusrcb, 2'b00);
        chk2("EX_R ALUOp=10",   aluop,   2'b10);
        @(negedge clk); expect_state("R: EX_R->WB", S_WB);
        chk1("WB RegWrite",       regwrite,  1'b1);
        chk2("WB ResultSrc=ALUOut", resultsrc, 2'b00);
        @(negedge clk); expect_state("R: WB->FETCH1", S_FETCH1);

        //=============================================== mul: same path, WB = MulOut
        clear_d; d1 = 1'b1; ismul = 1'b1; to_decode();
        @(negedge clk); expect_state("mul: DECODE->EX_R", S_EX_R);
        chk2("mul EX_R ALUSrcA=A",  alusrca, 2'b10);
        chk2("mul EX_R ALUSrcB=WD", alusrcb, 2'b00);
        chk2("mul EX_R ALUOp=10",   aluop,   2'b10);
        chk1("mul EX_R no RegWrite", regwrite, 1'b0);
        @(negedge clk); expect_state("mul: EX_R->WB", S_WB);
        chk1("mul WB RegWrite",       regwrite,  1'b1);
        chk2("mul WB ResultSrc=MulOut", resultsrc, 2'b11);
        chk1("mul WB no PCUpdate",    pcupdate,  1'b0);
        @(negedge clk); expect_state("mul: WB->FETCH1", S_FETCH1);
        @(negedge clk);
        chk2("mul: FETCH2 ResultSrc still 10", resultsrc, 2'b10);

        //=============================================== I-type path
        clear_d; d2 = 1'b1; to_decode();
        @(negedge clk); expect_state("I: DECODE->EX_I", S_EX_I);
        chk2("EX_I ALUSrcA=A",   alusrca, 2'b10);
        chk2("EX_I ALUSrcB=Imm", alusrcb, 2'b01);
        @(negedge clk); expect_state("I: EX_I->WB", S_WB);
        @(negedge clk); expect_state("I: WB->FETCH1", S_FETCH1);

        //=============================================== I-custom path (seqi/snei/slei)
        clear_d; d3 = 1'b1; to_decode();
        @(negedge clk); expect_state("custom: DECODE->EX_I", S_EX_I);
        chk2("custom EX_I ALUSrcA=A",   alusrca, 2'b10);
        chk2("custom EX_I ALUSrcB=Imm", alusrcb, 2'b01);
        chk2("custom EX_I ALUOp=10",    aluop,   2'b10);
        @(negedge clk); expect_state("custom: EX_I->WB", S_WB);
        chk1("custom WB RegWrite",        regwrite,  1'b1);
        chk2("custom WB ResultSrc=ALUOut", resultsrc, 2'b00);
        @(negedge clk); expect_state("custom: WB->FETCH1", S_FETCH1);

        //=============================================== lui  (ALUSrcA = 0)
        clear_d; d9 = 1'b1; to_decode();
        @(negedge clk); expect_state("lui: ->EX_I", S_EX_I);
        chk2("lui ALUSrcA must be 11 (zero)", alusrca, 2'b11);
        @(negedge clk); expect_state("lui: ->WB", S_WB);
        @(negedge clk);

        //=============================================== auipc (ALUSrcA = OldPC)
        clear_d; d10 = 1'b1; to_decode();
        @(negedge clk); expect_state("auipc: ->EX_I", S_EX_I);
        chk2("auipc ALUSrcA must be 01 (OldPC)", alusrca, 2'b01);
        @(negedge clk); expect_state("auipc: ->WB", S_WB);
        @(negedge clk);

        //=============================================== lw path
        clear_d; d4 = 1'b1; to_decode();
        @(negedge clk); expect_state("lw: ->ADR", S_ADR);
        chk2("ADR ALUSrcA=A",   alusrca, 2'b10);
        chk2("ADR ALUSrcB=Imm", alusrcb, 2'b01);
        chk2("ADR ALUOp=add",   aluop,   2'b00);
        @(negedge clk); expect_state("lw: ADR->MEMREAD", S_MEMREAD);
        chk1("MEMREAD AdrSrc=Result", adrsrc,    1'b1);
        chk2("MEMREAD ResultSrc=00",  resultsrc, 2'b00);
        @(negedge clk); expect_state("lw: MEMREAD->WB_L", S_WB_L);
        chk1("WB_L RegWrite",          regwrite,  1'b1);
        chk2("WB_L ResultSrc=ReadData",resultsrc, 2'b01);
        @(negedge clk); expect_state("lw: WB_L->FETCH1", S_FETCH1);

        //=============================================== sw path
        clear_d; d5 = 1'b1; to_decode();
        @(negedge clk); expect_state("sw: ->ADR", S_ADR);
        @(negedge clk); expect_state("sw: ADR->MEMWRITE", S_MEMWRITE);
        chk1("MEMWRITE MemWrite",     memwrite,  1'b1);
        chk1("MEMWRITE AdrSrc",       adrsrc,    1'b1);
        chk2("MEMWRITE ResultSrc=00", resultsrc, 2'b00);
        chk1("MEMWRITE no RegWrite",  regwrite,  1'b0);
        @(negedge clk); expect_state("sw: MEMWRITE->FETCH1", S_FETCH1);

        //=============================================== branch path
        clear_d; d6 = 1'b1; to_decode();
        @(negedge clk); expect_state("br: ->BRANCH", S_BRANCH);
        chk1("BRANCH Branch",        branch,    1'b1);
        chk1("BRANCH PCUpdate is 0", pcupdate,  1'b0);
        chk2("BRANCH ALUSrcA=A",     alusrca,   2'b10);
        chk2("BRANCH ALUSrcB=WD",    alusrcb,   2'b00);
        chk2("BRANCH ALUOp=01",      aluop,     2'b01);
        chk2("BRANCH ResultSrc=00",  resultsrc, 2'b00);
        @(negedge clk); expect_state("br: BRANCH->FETCH1", S_FETCH1);

        //=============================================== jal path
        clear_d; d7 = 1'b1; to_decode();
        @(negedge clk); expect_state("jal: ->JAL", S_JAL);
        chk1("JAL PCUpdate", pcupdate, 1'b1);
        chk2("JAL ResultSrc must be 00 (ALUOut register)", resultsrc, 2'b00);
        @(negedge clk); expect_state("jal: JAL->JALWB", S_JALWB);
        chk1("JALWB RegWrite", regwrite, 1'b1);
        chk2("JALWB ResultSrc must be 10 (ALUResult)", resultsrc, 2'b10);
        chk2("JALWB ALUSrcA=OldPC", alusrca, 2'b01);
        chk2("JALWB ALUSrcB=1",     alusrcb, 2'b10);
        chk2("JALWB ALUOp=add",     aluop,   2'b00);
        chk1("JALWB PCUpdate is 0", pcupdate, 1'b0);
        @(negedge clk); expect_state("jal: JALWB->FETCH1", S_FETCH1);

        //=============================================== jr path
        clear_d; d8 = 1'b1; to_decode();
        @(negedge clk); expect_state("jr: ->JR", S_JR);
        chk1("JR PCUpdate",        pcupdate,  1'b1);
        chk2("JR ALUSrcA=A",       alusrca,   2'b10);
        chk2("JR ALUOp=passA",     aluop,     2'b11);
        chk2("JR ResultSrc=10",    resultsrc, 2'b10);
        @(negedge clk); expect_state("jr: JR->FETCH1", S_FETCH1);

        //=============================================== halt
        clear_d; d11 = 1'b1; to_decode();
        @(negedge clk); expect_state("halt: ->HALT", S_HALT);
        @(negedge clk); expect_state("halt sticks 1", S_HALT);
        @(negedge clk); expect_state("halt sticks 2", S_HALT);
        chk1("HALT no writes", regwrite|memwrite|pcupdate|irwrite, 1'b0);

        //=============================================== illegal -> HALT
        clear_d; illegal = 1'b1; to_decode();
        @(negedge clk); expect_state("illegal -> HALT", S_HALT);

        //=============================================== step_en pause
        clear_d; d1 = 1'b1; to_decode();
        @(negedge clk); expect_state("pause: EX_R", S_EX_R);
        step_en = 1'b0;
        @(negedge clk); expect_state("pause: WB", S_WB);
        @(negedge clk); expect_state("pause: WB->INIT", S_INIT);
        @(negedge clk); expect_state("stays in INIT", S_INIT);
        step_en = 1'b1;
        @(negedge clk); expect_state("resumes to FETCH1", S_FETCH1);

        //=============================================== reset from anywhere
        @(negedge clk); reset = 1'b1;
        @(negedge clk); expect_state("reset -> INIT", S_INIT);

        $display("--- tb_mainfsm: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_mainfsm PASSED ***");
        else             $display("*** tb_mainfsm FAILED ***");
        $finish;
    end

endmodule
