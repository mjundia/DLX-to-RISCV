//==============================================================================
// top.v  --  CPU + memory
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// LED is the low 16 bits of the LED register (word 0xFF0).  halted is 1 while
// the FSM is in HALT.  pc_dbg and dbg_regaddr / dbg_regdata are for the UART
// report on the board.
//==============================================================================

`timescale 1ns / 1ps

module top #(
    parameter PROGRAM = "program.bin"
)(
    input         clk,
    input         reset,
    input         step_en,
    output [15:0] LED,
    output        halted,
    output [31:0] pc_dbg,
    input  [4:0]  dbg_regaddr,
    output [31:0] dbg_regdata
);

    wire [31:0] memaddr, writedata, readdata, led_reg;
    wire        memwrite;
    wire [3:0]  state_dbg;

    riscv u_cpu(
        .clk(clk), .reset(reset), .step_en(step_en),
        .memaddr(memaddr), .writedata(writedata), .memwrite(memwrite),
        .readdata(readdata),
        .pc_dbg(pc_dbg), .state_dbg(state_dbg),
        .dbg_regaddr(dbg_regaddr), .dbg_regdata(dbg_regdata));

    memory #(.PROGRAM(PROGRAM)) u_mem(
        .clk(clk), .reset(reset), .addr(memaddr), .writedata(writedata),
        .memwrite(memwrite), .readdata(readdata), .led_reg(led_reg));

    assign LED = led_reg[15:0];

    assign halted = (state_dbg == 4'd15);   // S_HALT in mainfsm.v

endmodule
