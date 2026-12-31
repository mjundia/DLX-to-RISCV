//==============================================================================
// riscv.v  --  CPU core: controller + datapath
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//==============================================================================

`timescale 1ns / 1ps

module riscv(
    input             clk,
    input             reset,
    input             step_en,

    // memory
    input      [31:0] readdata,
    output     [31:0] memaddr,
    output     [31:0] writedata,
    output            memwrite,

    // debug
    output     [31:0] pc_dbg,
    output     [3:0]  state_dbg,

    // spare register file port, for the UART report
    input      [4:0]  dbg_regaddr,
    output     [31:0] dbg_regdata
);

    wire [2:0] funct3;
    wire       zero, alu_lsb;
    wire       pcwrite, irwrite, regwrite, adrsrc;
    wire [1:0] resultsrc, alusrca, alusrcb;
    wire [2:0] immsrc;
    wire [3:0] alucontrol;

    // the controller decodes readdata, the word IR is about to load
    controller u_c(
        .clk(clk), .reset(reset), .step_en(step_en),
        .funct3(funct3), .instr_next(readdata),
        .zero(zero), .alu_lsb(alu_lsb),
        .pcwrite(pcwrite), .irwrite(irwrite), .memwrite(memwrite),
        .regwrite(regwrite), .adrsrc(adrsrc), .resultsrc(resultsrc),
        .alusrca(alusrca), .alusrcb(alusrcb), .immsrc(immsrc),
        .alucontrol(alucontrol), .state(state_dbg));

    datapath u_d(
        .clk(clk), .reset(reset),
        .pcwrite(pcwrite), .irwrite(irwrite), .regwrite(regwrite),
        .adrsrc(adrsrc), .resultsrc(resultsrc), .alusrca(alusrca),
        .alusrcb(alusrcb), .immsrc(immsrc), .alucontrol(alucontrol),
        .readdata(readdata), .memaddr(memaddr), .writedata(writedata),
        .funct3(funct3),
        .zero(zero), .alu_lsb(alu_lsb),
        .pc_dbg(pc_dbg),
        .dbg_regaddr(dbg_regaddr), .dbg_regdata(dbg_regdata));

endmodule
