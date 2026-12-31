//==============================================================================
// immgen.v  --  Immediate generator
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Builds the sign-extended immediate for the format chosen by immsrc.
// Branch and jump offsets are in words, so no 0 bit is added at the bottom.
//==============================================================================

`timescale 1ns / 1ps

module immgen(
    input      [31:7] instr,
    input      [2:0]  immsrc,
    output reg [31:0] immext
);

    always @(*) begin
        case (immsrc)

            // I-type: addi, andi, ori, xori, slti, slli, srli,
            //         seqi, snei, slei, lw, jr
            3'b000: immext = {{20{instr[31]}}, instr[31:20]};

            // S-type: sw
            3'b001: immext = {{20{instr[31]}}, instr[31:25], instr[11:7]};

            // B-type: beq, bne, blt, bge          (word offset)
            3'b010: immext = {{20{instr[31]}}, instr[31], instr[7],
                              instr[30:25], instr[11:8]};

            // J-type: jal                         (word offset)
            3'b011: immext = {{12{instr[31]}}, instr[31], instr[19:12],
                              instr[20], instr[30:21]};

            // U-type: lui, auipc
            3'b100: immext = {instr[31:12], 12'b0};

            default: immext = 32'd0;

        endcase
    end

endmodule
