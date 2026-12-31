/******************************************************************************
 *  RISC-V-Style Educational CPU  --  Software Simulator (golden model)
 *  ---------------------------------------------------------------------------
 *  Instruction-level simulator for THIS project's CPU (multi-cycle RTL in
 *  rtl/, ISA in ISA_TABLE.md / "ISA_Table Final.pdf").  It is written to be
 *  bit-exact against the RTL so the two can be diffed automatically:
 *
 *    * UNIFIED memory: 4096 x 32-bit words holding code AND data, exactly
 *      like rtl/memory.v.  There is no separate imem/dmem.  Addresses are
 *      masked to 12 bits (addr[11:0]) on every access, as in the RTL.
 *    * Memory-mapped LED register at word 0xFF0: a sw to it drives the LEDs
 *      and still writes the underlying RAM word (shadowed), as in the RTL.
 *    * All 28 ISA instructions, including mul (signed, low 32 bits).
 *    * Word-addressed PC: PC = PC + 1; branch/jal immediates are WORD
 *      offsets; jal link = PC + 1; halt = opcode 0x0B / funct3 000.
 *    * Out-of-table encodings behave exactly like the RTL decoders
 *      (documented at each site), so differential fuzzing against the RTL
 *      agrees even on junk input.  Most such encodings print a warning;
 *      fields the RTL never looks at (e.g. funct7 of shifts, rd/imm of jr)
 *      are silently ignored, exactly as the RTL ignores them.
 *    * Predicts the RTL's exact multi-cycle cycle count from the FSM state
 *      costs (R/I/U 5, lw 6, sw 5, branch 4, jal 5, jr 4, +4 for the final
 *      fetch+decode of halt and the HALT state).  For tests/smoke.asm this
 *      prints 206, matching tb_top.
 *
 *  Input:   one memory image, auto-detected per line:
 *             - 32-character '0'/'1' lines  (output of tests/asm.exe,
 *               asm.py, asm_full.py -- the $readmemb format), or
 *             - hexadecimal lines           (course imem.txt style)
 *  Outputs: memout.txt -- final unified memory, one %08X word per line,
 *                         up to the last non-zero word
 *           regout.txt -- final register file, "R0:  00000000" style
 *
 *  Usage:   sim  <image.mem>  <memout.txt>  <regout.txt>  [max_steps]
 *
 *  Exit code: 0 = reached halt, 2 = step limit hit (runaway program),
 *             1 = usage / file error.
 ******************************************************************************/

#define _CRT_SECURE_NO_WARNINGS
#define __USE_MINGW_ANSI_STDIO 1   /* C99-compliant printf (%llu) on MinGW */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <stdint.h>
#include <ctype.h>

#define MEMORY_SIZE 4096u            /* 2^12 words, like rtl/memory.v        */
#define ADDR_MASK   0xFFFu           /* addr[11:0] indexes the array         */
#define NUM_REGS    32
#define LED_ADDR    0xFF0u
#define DEFAULT_MAX_STEPS 10000000ull

/* ---------------------------------------------------------------- state -- */
static uint32_t mem[MEMORY_SIZE];    /* unified instruction + data memory    */
static uint32_t reg[NUM_REGS];       /* R0..R31, R0 forced to 0              */
static uint32_t led       = 0;       /* memory-mapped LED register (0xFF0)   */
static uint32_t pc        = 0;       /* word-addressed                       */
static int      halt_flag = 0;
static uint64_t instret   = 0;       /* instructions executed                */
static uint64_t cycles    = 0;       /* predicted RTL cycles (see header)    */
static int      warnings  = 0;

/* --------------------------------------------------------------- opcodes - */
#define OP_R      0x33u
#define OP_I_ALU  0x13u
#define OP_LOAD   0x03u
#define OP_STORE  0x23u
#define OP_BRANCH 0x63u
#define OP_JAL    0x6Fu
#define OP_JR     0x67u
#define OP_LUI    0x37u
#define OP_AUIPC  0x17u
#define OP_CUSTOM 0x0Bu
#define HALT_WORD 0x0000000Bu

/* FSM state costs per instruction (rtl/mainfsm.v):
   FETCH1+FETCH2+DECODE = 3 for everyone, then
   EX+WB (R/I/custom/lui/auipc) = 2; ADR+MEMREAD+WB_L (lw) = 3;
   ADR+MEMWRITE (sw) = 2; BRANCH = 1; JAL+JALWB = 2; JR = 1.              */
#define CYC_ALU 5
#define CYC_LW  6
#define CYC_SW  5
#define CYC_BR  4
#define CYC_JAL 5
#define CYC_JR  4
/* halt / illegal: FETCH1+FETCH2+DECODE then the HALT state itself         */
#define CYC_HALT 4

/* ------------------------------------------------------------- decoding -- */
typedef struct {
    uint32_t raw;
    uint8_t  opcode, rd, funct3, rs1, rs2, funct7, shamt;
    int32_t  immI, immS, immB, immU, immJ;
} inst;

static int32_t sign_extend(uint32_t value, int bits)
{
    int shift = 32 - bits;
    return ((int32_t)(value << shift)) >> shift;
}

/* Field slices and immediate scrambles exactly as ISA_TABLE.md section 3
   (and rtl/immgen.v).  immB / immJ are WORD offsets: NO appended zero.    */
static inst parseinst(uint32_t word)
{
    inst i;
    i.raw    = word;
    i.opcode = (uint8_t)( word        & 0x7F);
    i.rd     = (uint8_t)((word >>  7) & 0x1F);
    i.funct3 = (uint8_t)((word >> 12) & 0x07);
    i.rs1    = (uint8_t)((word >> 15) & 0x1F);
    i.rs2    = (uint8_t)((word >> 20) & 0x1F);
    i.funct7 = (uint8_t)((word >> 25) & 0x7F);
    i.shamt  = (uint8_t)((word >> 20) & 0x1F);

    i.immI = sign_extend((word >> 20) & 0xFFF, 12);

    {   uint32_t hi = (word >> 25) & 0x7F, lo = (word >> 7) & 0x1F;
        i.immS = sign_extend((hi << 5) | lo, 12);
    }
    {   uint32_t b11 = (word >> 31) & 1, b10 = (word >> 7) & 1;
        uint32_t b94 = (word >> 25) & 0x3F, b30 = (word >> 8) & 0xF;
        i.immB = sign_extend((b11 << 11) | (b10 << 10) | (b94 << 4) | b30, 12);
    }
    i.immU = (int32_t)(word & 0xFFFFF000u);
    {   uint32_t j19 = (word >> 31) & 1, j1811 = (word >> 12) & 0xFF;
        uint32_t j10 = (word >> 20) & 1, j90   = (word >> 21) & 0x3FF;
        i.immJ = sign_extend((j19 << 19) | (j1811 << 11) | (j10 << 10) | j90, 20);
    }
    return i;
}

static void warn(const char *what, const inst *ins)
{
    warnings++;
    fprintf(stderr, "warning: %s at PC=0x%03X (raw=0x%08X) -- not an ISA-table "
                    "encoding; mirroring the RTL's behaviour\n",
            what, pc, ins->raw);
}

/* ------------------------------------------------------------ execution -- */
/* All arithmetic is done in uint32_t (wrap-around, no UB) and reinterpreted
   as signed only where the ISA says SIGNED.                                */
static void execute(const inst *ins)
{
    uint32_t a  = reg[ins->rs1];
    uint32_t b  = reg[ins->rs2];
    int32_t  as = (int32_t)a;
    int32_t  bs = (int32_t)b;
    uint8_t  rd = ins->rd;

    switch (ins->opcode) {

    case OP_R:                                            /* -------- R-type */
        switch (ins->funct3) {
        case 0x0:
            if      (ins->funct7 == 0x20) reg[rd] = a - b;          /* sub */
            else if (ins->funct7 == 0x01) reg[rd] = a * b;          /* mul:
                     low 32 bits; identical for signed and unsigned      */
            else {
                if (ins->funct7 != 0x00) warn("R-type funct7", ins);
                reg[rd] = a + b;                                    /* add */
            }
            break;
        case 0x7: reg[rd] = a & b;                    break;        /* and */
        case 0x6: reg[rd] = a | b;                    break;        /* or  */
        case 0x4: reg[rd] = a ^ b;                    break;        /* xor */
        case 0x2: reg[rd] = (as < bs) ? 1u : 0u;      break;   /* slt SIGNED */
        default:  /* RTL: aludec defaults to add */
            warn("R-type funct3", ins);
            reg[rd] = a + b;
            break;
        }
        pc++; cycles += CYC_ALU;
        break;

    case OP_I_ALU: {                                      /* -------- I-type */
        uint32_t iu = (uint32_t)ins->immI;
        switch (ins->funct3) {
        case 0x0: reg[rd] = a + iu;                          break; /* addi */
        case 0x7: reg[rd] = a & iu;                          break; /* andi */
        case 0x6: reg[rd] = a | iu;                          break; /* ori  */
        case 0x4: reg[rd] = a ^ iu;                          break; /* xori */
        case 0x2: reg[rd] = (as < ins->immI) ? 1u : 0u;      break; /* slti
                                                                      SIGNED */
        case 0x1: reg[rd] = a << ins->shamt;                 break; /* slli */
        case 0x5: reg[rd] = a >> ins->shamt;                 break; /* srli
                                                                      LOGICAL */
        default:  /* funct3 011: RTL executes it as addi (aludec default)  */
            warn("I-type funct3", ins);
            reg[rd] = a + iu;
            break;
        }
        pc++; cycles += CYC_ALU;
        break;
    }

    case OP_CUSTOM:                                       /* seqi/snei/slei/halt */
        switch (ins->funct3) {
        case 0x0:                                         /* halt            */
            if (ins->raw != HALT_WORD)
                warn("halt with nonzero fields (RTL halts on any "
                     "0x0B/funct3=000 word)", ins);
            halt_flag = 1;
            pc++;                    /* RTL: PC already advanced in FETCH2   */
            cycles += CYC_HALT;
            return;                  /* no instret++ for halt               */
        case 0x2: reg[rd] = (a == (uint32_t)ins->immI) ? 1u : 0u; break;
        case 0x5: reg[rd] = (a != (uint32_t)ins->immI) ? 1u : 0u; break;
        case 0x6: reg[rd] = (as <= ins->immI) ? 1u : 0u;          break;
        default:  /* RTL: instrdec asserts illegal -> sticky HALT           */
            warn("custom funct3 (RTL: illegal -> HALT)", ins);
            halt_flag = 1; pc++; cycles += CYC_HALT;
            return;
        }
        pc++; cycles += CYC_ALU;
        break;

    case OP_LOAD: {                                       /* ------------ lw */
        uint32_t addr = (a + (uint32_t)ins->immI) & ADDR_MASK;
        if (ins->funct3 != 0x2) warn("lw funct3 (RTL ignores it)", ins);
        reg[rd] = mem[addr];
        pc++; cycles += CYC_LW;
        break;
    }

    case OP_STORE: {                                      /* ------------ sw */
        uint32_t addr = (a + (uint32_t)ins->immS) & ADDR_MASK;
        if (ins->funct3 != 0x2) warn("sw funct3 (RTL ignores it)", ins);
        mem[addr] = b;
        if (addr == LED_ADDR) led = b;    /* LED shadow register             */
        pc++; cycles += CYC_SW;
        break;
    }

    case OP_BRANCH: {                                     /* ------ branches */
        int take;
        switch (ins->funct3) {
        case 0x0: take = (a == b);   break;               /* beq             */
        case 0x1: take = (a != b);   break;               /* bne             */
        case 0x4: take = (as < bs);  break;               /* blt SIGNED      */
        case 0x5: take = (as >= bs); break;               /* bge SIGNED      */
        default:  /* RTL: controller defaults branchtaken = 0               */
            warn("branch funct3 (RTL: never taken)", ins);
            take = 0;
            break;
        }
        pc += take ? (uint32_t)ins->immB : 1u;
        cycles += CYC_BR;
        break;
    }

    case OP_JAL:                                          /* ----------- jal */
        reg[rd] = pc + 1u;               /* link = address of jal + 1        */
        pc += (uint32_t)ins->immJ;
        cycles += CYC_JAL;
        break;

    case OP_JR:                                           /* ------------ jr */
        if (ins->funct3 != 0x0) warn("jr funct3 (RTL ignores it)", ins);
        pc = a;
        cycles += CYC_JR;
        break;

    case OP_LUI:                                          /* ----------- lui */
        reg[rd] = (uint32_t)ins->immU;
        pc++; cycles += CYC_ALU;
        break;

    case OP_AUIPC:                                        /* --------- auipc */
        reg[rd] = pc + (uint32_t)ins->immU;
        pc++; cycles += CYC_ALU;
        break;

    default:                                              /* unknown opcode  */
        /* RTL: instrdec asserts illegal, FSM goes to sticky HALT           */
        warn("unknown opcode (RTL: illegal -> HALT)", ins);
        halt_flag = 1; pc++; cycles += CYC_HALT;
        return;
    }

    reg[0] = 0;                          /* R0 is hard-wired to zero         */
    instret++;
}

/* ------------------------------------------------------------- file I/O -- */
/* One word per line; a line of exactly 32 '0'/'1' characters is binary
   ($readmemb style, what the assemblers emit), anything else is hex.       */
static void load_image(const char *path)
{
    FILE *f = fopen(path, "r");
    char  line[128];
    unsigned int i = 0;

    if (!f) { fprintf(stderr, "cannot open image '%s'\n", path); exit(1); }

    while (i < MEMORY_SIZE && fgets(line, sizeof(line), f)) {
        char *s = line, *e;
        size_t n;
        while (*s && isspace((unsigned char)*s)) s++;
        e = s + strlen(s);
        while (e > s && isspace((unsigned char)e[-1])) *--e = '\0';
        n = strlen(s);
        if (n == 0) continue;

        if (n == 32 && strspn(s, "01") == 32) {           /* binary line     */
            uint32_t w = 0;
            size_t k;
            for (k = 0; k < 32; k++) w = (w << 1) | (uint32_t)(s[k] - '0');
            mem[i++] = w;
        } else {                                          /* hex line        */
            char *end = NULL;
            unsigned long w = strtoul(s, &end, 16);
            if (end == s) {
                fprintf(stderr, "bad line %u in '%s': '%s'\n", i + 1, path, s);
                exit(1);
            }
            mem[i++] = (uint32_t)w;
        }
    }
    fclose(f);
}

static void write_memout(const char *path)
{
    FILE *f = fopen(path, "w");
    int   last = 0, i;
    if (!f) { perror("memout"); exit(1); }
    for (i = (int)MEMORY_SIZE - 1; i >= 0; --i)
        if (mem[i] != 0) { last = i; break; }
    for (i = 0; i <= last; ++i)
        fprintf(f, "%08X\n", mem[i]);
    fclose(f);
}

static void write_regout(const char *path)
{
    FILE *f = fopen(path, "w");
    char  label[8];
    int   i;
    if (!f) { perror("regout"); exit(1); }
    for (i = 0; i < NUM_REGS; ++i) {
        snprintf(label, sizeof(label), "R%d:", i);
        fprintf(f, "%-4s %08X\n", label, reg[i]);
    }
    fclose(f);
}

/* ----------------------------------------------------------------- main -- */
int main(int argc, char *argv[])
{
    uint64_t max_steps = DEFAULT_MAX_STEPS;
    uint64_t steps = 0;

    if (argc < 4) {
        fprintf(stderr,
            "Usage: %s <image.mem> <memout.txt> <regout.txt> [max_steps]\n"
            "  image: one word per line, 32-char binary ($readmemb) or hex\n",
            argv[0]);
        return 1;
    }
    if (argc > 4) max_steps = strtoull(argv[4], NULL, 0);

    memset(mem, 0, sizeof(mem));
    memset(reg, 0, sizeof(reg));
    load_image(argv[1]);

    cycles = 0;   /* testbenches count FETCH1..HALT inclusive; CYC_HALT's +4
                     (F1+F2+DECODE+HALT) makes the totals line up exactly   */

    while (!halt_flag && steps < max_steps) {
        inst cur = parseinst(mem[pc & ADDR_MASK]);        /* unified fetch   */
        execute(&cur);
        steps++;
    }

    write_memout(argv[2]);
    write_regout(argv[3]);

    printf("halted=%d  instructions=%llu  predicted_rtl_cycles=%llu  "
           "final_PC=0x%03X  LED=0x%08X  warnings=%d\n",
           halt_flag,
           (unsigned long long)instret,
           (unsigned long long)cycles,
           pc, led, warnings);

    if (!halt_flag) {
        fprintf(stderr, "step limit (%llu) reached without halt\n",
                (unsigned long long)max_steps);
        return 2;
    }
    return 0;
}
