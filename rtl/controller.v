//==============================================================================
// controller.v  --  Control unit
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Main FSM, instruction decoder, ALU decoder and the branch decision
// (PCWrite = PCUpdate | (Branch & BranchTaken)).
// The decoders read ReadData, the word being fetched, and their outputs are
// saved together with IR.  This way the decode is ready one cycle earlier
// and is not on the slow paths (needed for 80 MHz).
//==============================================================================

`timescale 1ns / 1ps

module controller(
    input             clk,
    input             reset,
    input             step_en,

    input      [2:0]  funct3,       // IR[14:12], for the branch decision
    input      [31:0] instr_next,   // ReadData: the word IR loads in FETCH2
    input             zero,
    input             alu_lsb,      // ALUResult[0], for blt / bge

    output            pcwrite,
    output            irwrite,
    output            memwrite,
    output            regwrite,
    output            adrsrc,
    output     [1:0]  resultsrc,
    output     [1:0]  alusrca,
    output     [1:0]  alusrcb,
    output reg [2:0]  immsrc,
    output reg [3:0]  alucontrol,
    output     [3:0]  state         // current state, used for halted
);

    localparam ALU_ADD = 4'b0000, ALU_SUB = 4'b0001, ALU_MUL = 4'b1000,
               ALU_PASSA = 4'b1101;

    wire [1:0] aluop;
    wire       pcupdate, branch;

    //------------------------------------------- decoders, on the next word
    wire [6:0] nx_opcode = instr_next[6:0];
    wire [2:0] nx_funct3 = instr_next[14:12];
    wire [6:0] nx_funct7 = instr_next[31:25];

    wire [10:0] nx_d;                     // d1 .. d11 in bits 0 .. 10
    wire        nx_illegal;
    wire [2:0]  nx_immsrc;
    wire [3:0]  nx_alu_full, nx_alu_branch;

    instrdec u_instrdec(
        .opcode(nx_opcode), .funct3(nx_funct3),
        .d1(nx_d[0]), .d2(nx_d[1]), .d3(nx_d[2]), .d4(nx_d[3]), .d5(nx_d[4]),
        .d6(nx_d[5]), .d7(nx_d[6]), .d8(nx_d[7]), .d9(nx_d[8]), .d10(nx_d[9]),
        .d11(nx_d[10]), .immsrc(nx_immsrc), .illegal(nx_illegal));

    aludec u_aludec_full(
        .aluop(2'b10), .opcode(nx_opcode), .funct3(nx_funct3),
        .funct7(nx_funct7), .alucontrol(nx_alu_full));

    aludec u_aludec_branch(
        .aluop(2'b01), .opcode(nx_opcode), .funct3(nx_funct3),
        .funct7(nx_funct7), .alucontrol(nx_alu_branch));

    //------------------------------------------ registered with IRWrite
    reg [10:0] d;
    reg        illegal, ismul;
    reg [3:0]  alu_full, alu_branch;

    always @(posedge clk) begin
        if (reset) begin                  // decode of word 0 (IR resets to 0)
            d          <= 11'd0;
            illegal    <= 1'b1;
            immsrc     <= 3'b000;
            alu_full   <= ALU_ADD;
            alu_branch <= ALU_SUB;
            ismul      <= 1'b0;
        end
        else if (irwrite) begin
            d          <= nx_d;
            illegal    <= nx_illegal;
            immsrc     <= nx_immsrc;
            alu_full   <= nx_alu_full;
            alu_branch <= nx_alu_branch;
            ismul      <= (nx_alu_full == ALU_MUL);
        end
    end

    //-------------------------------------------------------------- ALUControl
    always @(*) begin
        case (aluop)
            2'b00:   alucontrol = ALU_ADD;
            2'b01:   alucontrol = alu_branch;
            2'b10:   alucontrol = alu_full;
            default: alucontrol = ALU_PASSA;
        endcase
    end

    //------------------------------------------------------------------ FSM
    mainfsm u_mainfsm(
        .clk(clk), .reset(reset), .step_en(step_en),
        .d1(d[0]), .d2(d[1]), .d3(d[2]), .d4(d[3]), .d5(d[4]), .d6(d[5]),
        .d7(d[6]), .d8(d[7]), .d9(d[8]), .d10(d[9]), .d11(d[10]),
        .illegal(illegal), .ismul(ismul),
        .pcupdate(pcupdate), .branch(branch), .irwrite(irwrite),
        .memwrite(memwrite), .regwrite(regwrite), .adrsrc(adrsrc),
        .resultsrc(resultsrc), .alusrca(alusrca), .alusrcb(alusrcb),
        .aluop(aluop), .state(state));

    //------------------------------------------------------- branch decision
    reg branchtaken;
    always @(*) begin
        case (funct3)
            3'b000:  branchtaken =  zero;      // beq
            3'b001:  branchtaken = ~zero;      // bne
            3'b100:  branchtaken =  alu_lsb;   // blt
            3'b101:  branchtaken = ~alu_lsb;   // bge
            default: branchtaken = 1'b0;
        endcase
    end

    assign pcwrite = pcupdate | (branch & branchtaken);

endmodule
