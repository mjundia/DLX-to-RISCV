//==============================================================================
// alu.v  --  Arithmetic / Logic Unit
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Combinational ALU.  slt and sle are signed, shifts use b[4:0].
// mul is done in mul.v, so code 1000 gives 0 here.
//==============================================================================

`timescale 1ns / 1ps

module alu(
    input      [31:0] a,
    input      [31:0] b,
    input      [3:0]  alucontrol,
    output reg [31:0] result,
    output            zero
);

    // signed views of the operands
    wire signed [31:0] as = a;
    wire signed [31:0] bs = b;

    always @(*) begin
        case (alucontrol)
            4'b0000: result = a + b;                            // add
            4'b0001: result = a - b;                            // sub
            4'b0010: result = a & b;                            // and
            4'b0011: result = a | b;                            // or
            4'b0100: result = a ^ b;                            // xor
            4'b0101: result = (as <  bs) ? 32'd1 : 32'd0;       // slt  signed
            4'b0110: result = a << b[4:0];                       // sll
            4'b0111: result = a >> b[4:0];                       // srl  logical
            4'b1000: result = 32'd0;                             // mul: see mul.v
            4'b1001: result = b;                                 // passB (lui)
            4'b1010: result = (a  == b ) ? 32'd1 : 32'd0;        // seq
            4'b1011: result = (a  != b ) ? 32'd1 : 32'd0;        // sne
            4'b1100: result = (as <= bs) ? 32'd1 : 32'd0;        // sle  signed
            4'b1101: result = a;                                 // passA (jr)
            default: result = 32'd0;                             // 1110, 1111
        endcase
    end

    assign zero = (result == 32'd0);        // for beq / bne

endmodule
