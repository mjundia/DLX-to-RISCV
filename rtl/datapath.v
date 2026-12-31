//==============================================================================
// datapath.v  --  Multi-cycle datapath
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// PC, OldPC, IR, register file, A / WriteData, ALU, ALUOut and the
// multiplier.  OldPC holds the address of the instruction being executed,
// because PC has already moved on to PC + 1.
//
//   AdrSrc    0=PC  1=Result
//   ALUSrcA   00=PC  01=OldPC  10=A  11=0
//   ALUSrcB   00=WriteData  01=ImmExt  10=1
//   ResultSrc 00=ALUOut  01=ReadData  10=ALUResult  11=MulOut
//==============================================================================

`timescale 1ns / 1ps

module datapath(
    input             clk,
    input             reset,

    // control in
    input             pcwrite,
    input             irwrite,
    input             regwrite,
    input             adrsrc,
    input      [1:0]  resultsrc,
    input      [1:0]  alusrca,
    input      [1:0]  alusrcb,
    input      [2:0]  immsrc,
    input      [3:0]  alucontrol,

    // memory interface
    input      [31:0] readdata,
    output     [31:0] memaddr,
    output     [31:0] writedata,

    // to the controller
    output     [2:0]  funct3,
    output            zero,
    output            alu_lsb,

    // debug
    output     [31:0] pc_dbg,

    // spare register file port, for the UART report
    input      [4:0]  dbg_regaddr,
    output     [31:0] dbg_regdata
);

    wire [31:0] pc, oldpc, instr, immext;
    wire [31:0] rd1, rd2, a_reg, wd_reg;
    wire [31:0] srca, srcb, aluresult, aluout, result;

    //--------------------------------------------------------------- PC
    flopenr #(32) u_pc   (.clk(clk), .reset(reset), .en(pcwrite),
                          .d(result), .q(pc));

    // OldPC and IR load together, both on IRWrite, both in FETCH2
    flopenr #(32) u_oldpc(.clk(clk), .reset(reset), .en(irwrite),
                          .d(pc), .q(oldpc));
    flopenr #(32) u_ir   (.clk(clk), .reset(reset), .en(irwrite),
                          .d(readdata), .q(instr));

    //------------------------------------------------- instruction fields
    assign funct3 = instr[14:12];

    //----------------------------------------------------- register file
    // port D (ad / rdd) is only read by the UART report
    regfile u_rf(.clk(clk), .we3(regwrite),
                 .a1(instr[19:15]), .a2(instr[24:20]), .a3(instr[11:7]),
                 .ad(dbg_regaddr), .wd3(result),
                 .rd1(rd1), .rd2(rd2), .rdd(dbg_regdata));

    flopr #(32) u_a (.clk(clk), .reset(reset), .d(rd1), .q(a_reg));
    flopr #(32) u_wd(.clk(clk), .reset(reset), .d(rd2), .q(wd_reg));

    assign writedata = wd_reg;

    //-------------------------------------------------- immediate generator
    immgen u_immgen(.instr(instr[31:7]), .immsrc(immsrc), .immext(immext));

    //----------------------------------------------------------- ALU input
    mux4 #(32) u_srca(.d0(pc), .d1(oldpc), .d2(a_reg), .d3(32'd0),
                      .s(alusrca), .y(srca));
    mux3 #(32) u_srcb(.d0(wd_reg), .d1(immext), .d2(32'd1),
                      .s(alusrcb), .y(srcb));

    alu u_alu(.a(srca), .b(srcb), .alucontrol(alucontrol),
              .result(aluresult), .zero(zero));

    assign alu_lsb = aluresult[0];

    flopr #(32) u_aluout(.clk(clk), .reset(reset), .d(aluresult), .q(aluout));

    //----------------------------------------------------------- multiplier
    // operands come straight from A and WriteData (mul is R-type only)
    wire [31:0] mulout;
    mul u_mul(.clk(clk), .a(a_reg), .b(wd_reg), .p(mulout));

    //-------------------------------------------------------- result select
    mux4 #(32) u_result(.d0(aluout), .d1(readdata), .d2(aluresult), .d3(mulout),
                        .s(resultsrc), .y(result));

    //--------------------------------------------------------- memory address
    mux2 #(32) u_adr(.d0(pc), .d1(result), .s(adrsrc), .y(memaddr));

    //------------------------------------------------------------- debug
    assign pc_dbg = pc;

endmodule
