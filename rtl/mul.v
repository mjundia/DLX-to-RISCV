//==============================================================================
// mul.v  --  Multiplier
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// 32 x 32 multiply, keeps the low 32 bits, result in a register.
// a and b are the A and WriteData registers; WB writes p to R[rd].
//==============================================================================

`timescale 1ns / 1ps

module mul(
    input             clk,
    input      [31:0] a,
    input      [31:0] b,
    output reg [31:0] p
);

    always @(posedge clk) p <= a * b;

endmodule
