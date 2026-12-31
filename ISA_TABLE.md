# ISA Reference — RISC-V-Style Educational CPU (from "ISA_Table Final.pdf")

Transcribed from the authoritative course document. The PDF describes the ISA
for the single-cycle version; the ISA is implementation-independent. In the
multi-cycle RTL, "PC" in every RTL-meaning equation below is the address of
the instruction currently executing, which the datapath holds in **OldPC**
(the architectural PC has already advanced to PC+1 in FETCH2).

## 1. Registers

32 GPRs, 32 bits, named R0..R31 (assembly also accepts x0..x31; encoding is
the plain 5-bit index). **R0 is hardwired to zero.**

## 2. Word-addressed PC

PC_normal = PC + 1. Instruction memory is indexed directly by PC; each
instruction occupies one word. **jal writes PC + 1 as the link value.**
**Branch and jump immediates are WORD offsets** (no byte shift anywhere).

## 3. Immediates

| Imm    | Used by                              | Bits used                                      |
|--------|--------------------------------------|------------------------------------------------|
| immI   | I-type ALU, lw, jr, custom compares  | instr[31:20], sign-extended                    |
| immS   | sw                                   | {instr[31:25], instr[11:7]}, sign-extended     |
| immB   | beq bne blt bge                      | {instr[31], instr[7], instr[30:25], instr[11:8]}, sign-extended, 12-bit WORD offset |
| immU   | lui auipc                            | {instr[31:12], 12'b0}                          |
| immJ   | jal                                  | {instr[31], instr[19:12], instr[20], instr[30:21]}, sign-extended, 20-bit WORD offset |
| shamt  | slli srli                            | instr[24:20]                                   |

Equations:
- immI = {{20{instr[31]}}, instr[31:20]}
- immS = {{20{instr[31]}}, instr[31:25], instr[11:7]}
- immB_word = {{20{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8]}
- immU = {instr[31:12], 12'b0}
- immJ_word = {{12{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21]}
- Branch: PC_next = PC + immB_word when taken, else PC + 1
- jal: R[rd] = PC + 1; PC_next = PC + immJ_word
- auipc: R[rd] = PC + immU        lui: R[rd] = immU

## 4. Final ISA subset — 28 instructions (Table 3)

| Instr | Type     | Opcode  | funct3 | funct7  | RTL meaning (PC = PC+1 unless stated)             |
|-------|----------|---------|--------|---------|---------------------------------------------------|
| add   | R        | 0110011 | 000    | 0000000 | R[rd] = R[rs1] + R[rs2]                           |
| sub   | R        | 0110011 | 000    | 0100000 | R[rd] = R[rs1] - R[rs2]                           |
| mul   | R        | 0110011 | 000    | 0000001 | R[rd] = (R[rs1] * R[rs2])[31:0]                   |
| and   | R        | 0110011 | 111    | 0000000 | R[rd] = R[rs1] AND R[rs2]                         |
| or    | R        | 0110011 | 110    | 0000000 | R[rd] = R[rs1] OR R[rs2]                          |
| xor   | R        | 0110011 | 100    | 0000000 | R[rd] = R[rs1] XOR R[rs2]                         |
| slt   | R        | 0110011 | 010    | 0000000 | R[rd] = (R[rs1] < R[rs2]) SIGNED                  |
| addi  | I        | 0010011 | 000    | –       | R[rd] = R[rs1] + immI                             |
| andi  | I        | 0010011 | 111    | –       | R[rd] = R[rs1] AND immI                           |
| ori   | I        | 0010011 | 110    | –       | R[rd] = R[rs1] OR immI                            |
| xori  | I        | 0010011 | 100    | –       | R[rd] = R[rs1] XOR immI                           |
| slti  | I        | 0010011 | 010    | –       | R[rd] = (R[rs1] < immI) SIGNED                    |
| slli  | I-shift  | 0010011 | 001    | 0000000 | R[rd] = R[rs1] << shamt                           |
| srli  | I-shift  | 0010011 | 101    | 0000000 | R[rd] = R[rs1] >> shamt (LOGICAL)                 |
| seqi  | I-custom | 0001011 | 010    | –       | R[rd] = (R[rs1] == immI)                          |
| snei  | I-custom | 0001011 | 101    | –       | R[rd] = (R[rs1] != immI)                          |
| slei  | I-custom | 0001011 | 110    | –       | R[rd] = (R[rs1] <= immI) SIGNED                   |
| lw    | I        | 0000011 | 010    | –       | R[rd] = DataMem[R[rs1] + immI]                    |
| sw    | S        | 0100011 | 010    | –       | DataMem[R[rs1] + immS] = R[rs2]                   |
| beq   | B        | 1100011 | 000    | –       | if R[rs1] == R[rs2]: PC = PC + immB_word          |
| bne   | B        | 1100011 | 001    | –       | if R[rs1] != R[rs2]: PC = PC + immB_word          |
| blt   | B        | 1100011 | 100    | –       | if R[rs1] <  R[rs2] SIGNED: PC = PC + immB_word   |
| bge   | B        | 1100011 | 101    | –       | if R[rs1] >= R[rs2] SIGNED: PC = PC + immB_word   |
| jal   | J        | 1101111 | –      | –       | R[rd] = PC + 1; PC = PC + immJ_word               |
| jr    | I        | 1100111 | 000    | –       | PC = R[rs1]; encoded rd = R0, immI = 0            |
| lui   | U        | 0110111 | –      | –       | R[rd] = immU                                      |
| auipc | U        | 0010111 | –      | –       | R[rd] = PC + immU                                 |
| halt  | Custom   | 0001011 | 000    | 0000000 | Stop, hold PC; fixed word 0x0000000B              |

Opcodes in hex: R=0x33, I=0x13, I-custom/halt=0x0B, lw=0x03, sw=0x23,
branch=0x63, jal=0x6F, jr=0x67, lui=0x37, auipc=0x17.

## 5. Verified encoding examples (Table 4, full 32-bit binaries)

| Assembly           | Binary                             |
|--------------------|------------------------------------|
| add  R5, R1, R2    | 00000000001000001000001010110011   |
| mul  R5, R1, R2    | 00000010001000001000001010110011   |
| addi R5, R1, 10    | 00000000101000001000001010010011   |
| slli R5, R1, 2     | 00000000001000001001001010010011   |
| lw   R5, 4(R1)     | 00000000010000001010001010000011   |
| sw   R5, 8(R1)     | 00000000010100001010010000100011   |
| beq  R1, R2, +4    | 00000000001000001000010001100011   |
| lui  R5, 0x12345   | 00010010001101000101001010110111   |
| jal  R1, +4        | 00000000100000000000000011101111   |
| jr   R1            | 00000000000000001000000001100111   |
| seqi R5, R1, 10    | 00000000101000001010001010001011   |
| halt               | 00000000000000000000000000001011   |
