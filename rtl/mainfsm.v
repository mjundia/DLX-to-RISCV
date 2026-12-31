//==============================================================================
// mainfsm.v  --  Main control FSM (16 states, as in the state diagram)
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
//   S0  INIT       S4  EX_R    S8   MEMREAD    S12  JAL
//   S1  FETCH1     S5  EX_I    S9   WB_L       S13  JALWB
//   S2  FETCH2     S6  WB      S10  MEMWRITE   S14  JR
//   S3  DECODE     S7  ADR     S11  BRANCH     S15  HALT
//
// A memory read takes one cycle, so fetch is FETCH1 + FETCH2 and a load is
// MEMREAD + WB_L.  For mul, WB writes the multiplier output (ResultSrc 11).
//==============================================================================

`timescale 1ns / 1ps

module mainfsm(
    input            clk,
    input            reset,
    input            step_en,
    input            d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11,
    input            illegal,
    input            ismul,         // R-type mul: WB takes the multiplier

    output reg       pcupdate,
    output reg       branch,
    output reg       irwrite,
    output reg       memwrite,
    output reg       regwrite,
    output reg       adrsrc,
    output reg [1:0] resultsrc,
    output reg [1:0] alusrca,
    output reg [1:0] alusrcb,
    output reg [1:0] aluop,
    output     [3:0] state
);

    localparam S_INIT     = 4'd0,  S_FETCH1   = 4'd1,  S_FETCH2 = 4'd2,
               S_DECODE   = 4'd3,  S_EX_R     = 4'd4,  S_EX_I   = 4'd5,
               S_WB       = 4'd6,  S_ADR      = 4'd7,  S_MEMREAD= 4'd8,
               S_WB_L     = 4'd9,  S_MEMWRITE = 4'd10, S_BRANCH = 4'd11,
               S_JAL      = 4'd12, S_JALWB    = 4'd13, S_JR     = 4'd14,
               S_HALT     = 4'd15;

    reg [3:0] cur, nxt;
    assign state = cur;

    //------------------------------------------------------- state register
    always @(posedge clk) begin
        if (reset) cur <= S_INIT;
        else       cur <= nxt;
    end

    // where to go when an instruction finishes
    wire [3:0] done = step_en ? S_FETCH1 : S_INIT;

    //---------------------------------------------------- next-state logic
    always @(*) begin
        case (cur)
            S_INIT:     nxt = step_en ? S_FETCH1 : S_INIT;
            S_FETCH1:   nxt = S_FETCH2;
            S_FETCH2:   nxt = S_DECODE;

            S_DECODE:   begin
                            if      (d1)                     nxt = S_EX_R;
                            else if (d2 | d3 | d9 | d10)     nxt = S_EX_I;
                            else if (d4 | d5)                nxt = S_ADR;
                            else if (d6)                     nxt = S_BRANCH;
                            else if (d7)                     nxt = S_JAL;
                            else if (d8)                     nxt = S_JR;
                            else                             nxt = S_HALT; // d11 or illegal
                        end

            S_EX_R:     nxt = S_WB;
            S_EX_I:     nxt = S_WB;
            S_WB:       nxt = done;

            S_ADR:      nxt = d4 ? S_MEMREAD : S_MEMWRITE;
            S_MEMREAD:  nxt = S_WB_L;
            S_WB_L:     nxt = done;
            S_MEMWRITE: nxt = done;

            S_BRANCH:   nxt = done;

            S_JAL:      nxt = S_JALWB;
            S_JALWB:    nxt = done;
            S_JR:       nxt = done;

            S_HALT:     nxt = S_HALT;
            default:    nxt = S_INIT;
        endcase
    end

    //--------------------------------------------------------- output logic
    always @(*) begin
        // defaults
        pcupdate  = 1'b0;
        branch    = 1'b0;
        irwrite   = 1'b0;
        memwrite  = 1'b0;
        regwrite  = 1'b0;
        adrsrc    = 1'b0;
        resultsrc = 2'b00;
        alusrca   = 2'b00;
        alusrcb   = 2'b00;
        aluop     = 2'b00;

        case (cur)

            // S0  hold, PC frozen
            S_INIT: ;

            // S1  MemAddr = PC
            S_FETCH1: begin
                adrsrc  = 1'b0;
                alusrca = 2'b00;      // PC
                alusrcb = 2'b10;      // 1
                aluop   = 2'b00;      // add  (result unused this cycle)
            end

            // S2  IR <- ReadData ; OldPC <- PC ; PC <- PC + 1
            S_FETCH2: begin
                adrsrc    = 1'b0;
                irwrite   = 1'b1;
                alusrca   = 2'b00;    // PC
                alusrcb   = 2'b10;    // 1
                aluop     = 2'b00;    // add
                resultsrc = 2'b10;    // ALUResult, computed this cycle
                pcupdate  = 1'b1;
            end

            // S3  A <- R[rs1] ; WriteData <- R[rs2] ;
            //     ALUOut <- OldPC + ImmExt   (branch / jal target)
            S_DECODE: begin
                alusrca = 2'b01;      // OldPC
                alusrcb = 2'b01;      // ImmExt
                aluop   = 2'b00;      // add
            end

            // S4  ALUOut <- A op WriteData
            S_EX_R: begin
                alusrca = 2'b10;      // A
                alusrcb = 2'b00;      // WriteData
                aluop   = 2'b10;      // decode from opcode/funct3/funct7
            end

            // S5  ALUOut <- SrcA op ImmExt
            //     SrcA is A normally, 0 for lui, OldPC for auipc
            S_EX_I: begin
                alusrca = d9  ? 2'b11 :      // lui   -> 0
                          d10 ? 2'b01 :      // auipc -> OldPC
                                2'b10;       // else  -> A
                alusrcb = 2'b01;      // ImmExt
                aluop   = 2'b10;
            end

            // S6  R[rd] <- ALUOut        (computed last cycle)
            //     R[rd] <- MulOut        for mul (product computed in EX_R)
            S_WB: begin
                regwrite  = 1'b1;
                resultsrc = ismul ? 2'b11 : 2'b00;
            end

            // S7  ALUOut <- A + ImmExt
            S_ADR: begin
                alusrca = 2'b10;      // A
                alusrcb = 2'b01;      // ImmExt (I for lw, S for sw)
                aluop   = 2'b00;      // add
            end

            // S8  MemAddr = ALUOut, read issued
            S_MEMREAD: begin
                adrsrc    = 1'b1;
                resultsrc = 2'b00;    // Result = ALUOut -> address
            end

            // S9  R[rd] <- ReadData
            S_WB_L: begin
                regwrite  = 1'b1;
                resultsrc = 2'b01;    // ReadData
            end

            // S10 Mem[ALUOut] <- WriteData
            S_MEMWRITE: begin
                adrsrc    = 1'b1;
                resultsrc = 2'b00;    // Result = ALUOut -> address
                memwrite  = 1'b1;
            end

            // S11 compare A, WriteData ; if taken PC <- ALUOut
            S_BRANCH: begin
                alusrca   = 2'b10;    // A
                alusrcb   = 2'b00;    // WriteData
                aluop     = 2'b01;    // branch compare
                resultsrc = 2'b00;    // ALUOut holds the target from S3
                branch    = 1'b1;
            end

            // S12 PC <- ALUOut  (target from S3, so ResultSrc = 00 not 10)
            S_JAL: begin
                resultsrc = 2'b00;
                pcupdate  = 1'b1;
            end

            // S13 R[rd] <- OldPC + 1  (ALUResult, computed this cycle)
            S_JALWB: begin
                alusrca   = 2'b01;    // OldPC
                alusrcb   = 2'b10;    // 1
                aluop     = 2'b00;    // add
                resultsrc = 2'b10;    // ALUResult
                regwrite  = 1'b1;
            end

            // S14 PC <- A
            S_JR: begin
                alusrca   = 2'b10;    // A
                aluop     = 2'b11;    // passA
                resultsrc = 2'b10;    // ALUResult
                pcupdate  = 1'b1;
            end

            // S15 stop
            S_HALT: ;

            default: ;
        endcase
    end

endmodule
