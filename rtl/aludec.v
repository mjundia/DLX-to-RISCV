//==============================================================================
// aludec.v  --  ALU decoder
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Chooses the ALU operation from ALUOp, opcode, funct3 and funct7:
//   aluop 00 = add, 01 = branch compare, 10 = from the instruction, 11 = passA
// funct7 is only checked for R-type (in I-type those bits are the immediate).
//==============================================================================

`timescale 1ns / 1ps

module aludec(
    input      [1:0] aluop,
    input      [6:0] opcode,
    input      [2:0] funct3,
    input      [6:0] funct7,
    output reg [3:0] alucontrol
);

    localparam ALU_ADD   = 4'b0000, ALU_SUB   = 4'b0001,
               ALU_AND   = 4'b0010, ALU_OR    = 4'b0011,
               ALU_XOR   = 4'b0100, ALU_SLT   = 4'b0101,
               ALU_SLL   = 4'b0110, ALU_SRL   = 4'b0111,
               ALU_MUL   = 4'b1000, ALU_PASSB = 4'b1001,
               ALU_SEQ   = 4'b1010, ALU_SNE   = 4'b1011,
               ALU_SLE   = 4'b1100, ALU_PASSA = 4'b1101;

    localparam OP_R      = 7'h33, OP_I     = 7'h13, OP_CUSTOM = 7'h0B,
               OP_LUI    = 7'h37, OP_AUIPC = 7'h17;

    always @(*) begin
        case (aluop)

            //---------------------------------------------- 00 : force add
            2'b00: alucontrol = ALU_ADD;

            //---------------------------------------------- 01 : branch
            2'b01: case (funct3)
                       3'b000:  alucontrol = ALU_SUB;   // beq -> Zero
                       3'b001:  alucontrol = ALU_SUB;   // bne -> ~Zero
                       3'b100:  alucontrol = ALU_SLT;   // blt -> result[0]
                       3'b101:  alucontrol = ALU_SLT;   // bge -> ~result[0]
                       default: alucontrol = ALU_SUB;
                   endcase

            //---------------------------------------------- 11 : force passA
            2'b11: alucontrol = ALU_PASSA;

            //---------------------------------------------- 10 : full decode
            default: begin
                case (opcode)

                    // R-type
                    OP_R: case (funct3)
                              3'b000: case (funct7)
                                          7'b0000000: alucontrol = ALU_ADD;
                                          7'b0100000: alucontrol = ALU_SUB;
                                          7'b0000001: alucontrol = ALU_MUL;
                                          default:    alucontrol = ALU_ADD;
                                      endcase
                              3'b111:  alucontrol = ALU_AND;
                              3'b110:  alucontrol = ALU_OR;
                              3'b100:  alucontrol = ALU_XOR;
                              3'b010:  alucontrol = ALU_SLT;
                              default: alucontrol = ALU_ADD;
                          endcase

                    // I-type ALU and shifts
                    OP_I: case (funct3)
                              3'b000:  alucontrol = ALU_ADD;   // addi
                              3'b111:  alucontrol = ALU_AND;   // andi
                              3'b110:  alucontrol = ALU_OR;    // ori
                              3'b100:  alucontrol = ALU_XOR;   // xori
                              3'b010:  alucontrol = ALU_SLT;   // slti
                              3'b001:  alucontrol = ALU_SLL;   // slli
                              3'b101:  alucontrol = ALU_SRL;   // srli
                              default: alucontrol = ALU_ADD;
                          endcase

                    // I-custom: seqi, snei, slei
                    OP_CUSTOM: case (funct3)
                              3'b010:  alucontrol = ALU_SEQ;   // seqi
                              3'b101:  alucontrol = ALU_SNE;   // snei
                              3'b110:  alucontrol = ALU_SLE;   // slei
                              default: alucontrol = ALU_ADD;   // halt: unused
                          endcase

                    OP_LUI:   alucontrol = ALU_PASSB;  // lui
                    OP_AUIPC: alucontrol = ALU_ADD;    // auipc: OldPC + immU

                    default:  alucontrol = ALU_ADD;
                endcase
            end
        endcase
    end

endmodule
