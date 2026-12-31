//==============================================================================
// instrdec.v  --  Instruction decoder
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Decodes opcode + funct3 into D1..D11 (the conditions in the state diagram)
// and ImmSrc.  Opcode 0x0B is shared by halt (funct3 000) and seqi/snei/slei.
// An unknown instruction sets `illegal` and the FSM goes to HALT.
//
//   D1 R-type   D2 I-type   D3 seqi/snei/slei   D4 lw    D5 sw     D6 branch
//   D7 jal      D8 jr       D9 lui              D10 auipc          D11 halt
//==============================================================================

`timescale 1ns / 1ps

module instrdec(
    input      [6:0] opcode,
    input      [2:0] funct3,
    output           d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11,
    output reg [2:0] immsrc,
    output           illegal
);

    localparam OP_R      = 7'h33,
               OP_I      = 7'h13,
               OP_CUSTOM = 7'h0B,
               OP_LW     = 7'h03,
               OP_SW     = 7'h23,
               OP_BR     = 7'h63,
               OP_JAL    = 7'h6F,
               OP_JR     = 7'h67,
               OP_LUI    = 7'h37,
               OP_AUIPC  = 7'h17;

    localparam IMM_I = 3'b000,
               IMM_S = 3'b001,
               IMM_B = 3'b010,
               IMM_J = 3'b011,
               IMM_U = 3'b100;

    // custom opcode 0x0B carries seqi (010), snei (101), slei (110)
    wire custom_f3_ok = (funct3 == 3'b010) ||
                        (funct3 == 3'b101) ||
                        (funct3 == 3'b110);

    assign d1  = (opcode == OP_R);
    assign d2  = (opcode == OP_I);
    assign d3  = (opcode == OP_CUSTOM) && custom_f3_ok;
    assign d4  = (opcode == OP_LW);
    assign d5  = (opcode == OP_SW);
    assign d6  = (opcode == OP_BR);
    assign d7  = (opcode == OP_JAL);
    assign d8  = (opcode == OP_JR);
    assign d9  = (opcode == OP_LUI);
    assign d10 = (opcode == OP_AUIPC);
    assign d11 = (opcode == OP_CUSTOM) && (funct3 == 3'b000);

    assign illegal = ~(d1 | d2 | d3 | d4 | d5 | d6 | d7 | d8 | d9 | d10 | d11);

    always @(*) begin
        case (opcode)
            OP_SW:    immsrc = IMM_S;
            OP_BR:    immsrc = IMM_B;
            OP_JAL:   immsrc = IMM_J;
            OP_LUI:   immsrc = IMM_U;
            OP_AUIPC: immsrc = IMM_U;
            default:  immsrc = IMM_I;   // R-type, I-type, custom, lw, jr
        endcase
    end

endmodule
