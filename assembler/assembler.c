#define _CRT_SECURE_NO_WARNINGS
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <stdint.h>

/* Assembler for the RISC-V-style ISA (ISA Table 6).
 * Assumes the input assembly is valid.
 * Usage:  asm  input.asm  output.bin
 * Output: one 32-char '0'/'1' line per instruction. */

#define MAX_LABEL_LENGTH 50
#define MAX_LINE_LENGTH  500
#define MAX_LABELS       1000
#define NUM_INSTRUCTIONS 28
#define MEMORY_SIZE      4096

typedef struct {
    char name[MAX_LABEL_LENGTH + 1];
    int  address;
} Label;

typedef enum {
    FMT_R,
    FMT_I,
    FMT_I_SHIFT,
    FMT_I_CUSTOM,
    FMT_I_LOAD,
    FMT_I_JR,
    FMT_S,
    FMT_B,
    FMT_U,
    FMT_J,
    FMT_HALT
} Format;

typedef struct {
    const char *mnemonic;
    Format      fmt;
    uint8_t     opcode;
    uint8_t     funct3;
    uint8_t     funct7;
} Instruction;

Label labels[MAX_LABELS];
int   label_count = 0;

uint32_t memory[MEMORY_SIZE];
int      max_pc = -1;

Instruction instructions[NUM_INSTRUCTIONS] = {
    { "add",   FMT_R,        0x33, 0x0, 0x00 },
    { "sub",   FMT_R,        0x33, 0x0, 0x20 },
    { "mul",   FMT_R,        0x33, 0x0, 0x01 },
    { "and",   FMT_R,        0x33, 0x7, 0x00 },
    { "or",    FMT_R,        0x33, 0x6, 0x00 },
    { "xor",   FMT_R,        0x33, 0x4, 0x00 },
    { "slt",   FMT_R,        0x33, 0x2, 0x00 },
    { "addi",  FMT_I,        0x13, 0x0, 0x00 },
    { "andi",  FMT_I,        0x13, 0x7, 0x00 },
    { "ori",   FMT_I,        0x13, 0x6, 0x00 },
    { "xori",  FMT_I,        0x13, 0x4, 0x00 },
    { "slti",  FMT_I,        0x13, 0x2, 0x00 },
    { "slli",  FMT_I_SHIFT,  0x13, 0x1, 0x00 },
    { "srli",  FMT_I_SHIFT,  0x13, 0x5, 0x00 },
    { "seqi",  FMT_I_CUSTOM, 0x0B, 0x2, 0x00 },
    { "snei",  FMT_I_CUSTOM, 0x0B, 0x5, 0x00 },
    { "slei",  FMT_I_CUSTOM, 0x0B, 0x6, 0x00 },
    { "lw",    FMT_I_LOAD,   0x03, 0x2, 0x00 },
    { "sw",    FMT_S,        0x23, 0x2, 0x00 },
    { "beq",   FMT_B,        0x63, 0x0, 0x00 },
    { "bne",   FMT_B,        0x63, 0x1, 0x00 },
    { "blt",   FMT_B,        0x63, 0x4, 0x00 },
    { "bge",   FMT_B,        0x63, 0x5, 0x00 },
    { "jal",   FMT_J,        0x6F, 0x0, 0x00 },
    { "jr",    FMT_I_JR,     0x67, 0x0, 0x00 },
    { "lui",   FMT_U,        0x37, 0x0, 0x00 },
    { "auipc", FMT_U,        0x17, 0x0, 0x00 },
    { "halt",  FMT_HALT,     0x0B, 0x0, 0x00 }
};

/* ---------- helpers ---------- */

static void str_lower(char *s)
{
    for (; *s; s++)
        *s = (char)tolower((unsigned char)*s);
}

/* Cut the line at the first '#' or '*' comment character. */
static void strip_comment(char *p)
{
    char *hash = strchr(p, '#');
    char *star = strchr(p, '*');
    char *cut  = NULL;

    if (hash && star)
        cut = (hash < star) ? hash : star;
    else if (hash)
        cut = hash;
    else if (star)
        cut = star;

    if (cut)
        *cut = '\0';
}

static int convert_str_to_int(const char *s)
{
    int            neg = 0;
    unsigned long  v;

    if (*s == '-') {
        neg = 1;
        s++;
    } else if (*s == '+') {
        s++;
    }

    if (s[0] == '0' && (s[1] == 'x' || s[1] == 'X'))
        v = strtoul(s + 2, NULL, 16);
    else if (s[0] == '0' && (s[1] == 'b' || s[1] == 'B'))
        v = strtoul(s + 2, NULL, 2);
    else
        v = strtoul(s, NULL, 10);

    return neg ? -(int)v : (int)v;
}

/* "R0".."R31" / "r0".."r31" -- caller guarantees valid form. */
static int getRegisterNumber(const char *name)
{
    return atoi(name + 1);
}

static const Instruction *find_instruction(const char *name)
{
    int i;
    for (i = 0; i < NUM_INSTRUCTIONS; i++) {
        if (strcmp(instructions[i].mnemonic, name) == 0)
            return &instructions[i];
    }
    return NULL;
}

static int find_label(const char *name)
{
    int i;
    for (i = 0; i < label_count; i++) {
        if (strcmp(labels[i].name, name) == 0)
            return labels[i].address;
    }
    return -1;
}

static int is_number_token(const char *s)
{
    return (isdigit((unsigned char)*s) || *s == '-' || *s == '+');
}

/* Parse "imm(Rn)" -> *imm_out, *reg_out  (assumes well-formed). */
static void parse_mem_operand(char *token, int *imm_out, int *reg_out)
{
    char *op = strchr(token, '(');
    char *cp = strchr(token, ')');
    *op = '\0';
    *cp = '\0';
    *imm_out = convert_str_to_int(token);
    *reg_out = getRegisterNumber(op + 1);
}

/* ---------- encoders ---------- */

static uint32_t encode_R(uint8_t f7, uint8_t rs2, uint8_t rs1,
                         uint8_t f3, uint8_t rd, uint8_t op)
{
    return ((uint32_t)(f7  & 0x7F) << 25)
         | ((uint32_t)(rs2 & 0x1F) << 20)
         | ((uint32_t)(rs1 & 0x1F) << 15)
         | ((uint32_t)(f3  & 0x07) << 12)
         | ((uint32_t)(rd  & 0x1F) <<  7)
         | (op & 0x7F);
}

static uint32_t encode_I(int imm, uint8_t rs1, uint8_t f3,
                         uint8_t rd, uint8_t op)
{
    return (((uint32_t)imm & 0xFFF) << 20)
         | ((uint32_t)(rs1 & 0x1F) << 15)
         | ((uint32_t)(f3  & 0x07) << 12)
         | ((uint32_t)(rd  & 0x1F) <<  7)
         | (op & 0x7F);
}

static uint32_t encode_I_shift(uint8_t f7, uint8_t shamt, uint8_t rs1,
                               uint8_t f3, uint8_t rd, uint8_t op)
{
    return ((uint32_t)(f7    & 0x7F) << 25)
         | ((uint32_t)(shamt & 0x1F) << 20)
         | ((uint32_t)(rs1   & 0x1F) << 15)
         | ((uint32_t)(f3    & 0x07) << 12)
         | ((uint32_t)(rd    & 0x1F) <<  7)
         | (op & 0x7F);
}

static uint32_t encode_S(int imm, uint8_t rs2, uint8_t rs1,
                         uint8_t f3, uint8_t op)
{
    uint32_t u  = (uint32_t)imm & 0xFFF;
    uint32_t hi = (u >> 5) & 0x7F;
    uint32_t lo =  u       & 0x1F;
    return (hi << 25)
         | ((uint32_t)(rs2 & 0x1F) << 20)
         | ((uint32_t)(rs1 & 0x1F) << 15)
         | ((uint32_t)(f3  & 0x07) << 12)
         | (lo << 7)
         | (op & 0x7F);
}

/* B-type scrambled immediate per ISA:
 *   instr[31]    = imm[11]
 *   instr[30:25] = imm[9:4]
 *   instr[11:8]  = imm[3:0]
 *   instr[7]     = imm[10]   */
static uint32_t encode_B(int imm, uint8_t rs2, uint8_t rs1,
                         uint8_t f3, uint8_t op)
{
    uint32_t u   = (uint32_t)imm & 0xFFF;
    uint32_t b11 = (u >> 11) & 0x1;
    uint32_t b94 = (u >>  4) & 0x3F;
    uint32_t b30 =  u        & 0xF;
    uint32_t b10 = (u >> 10) & 0x1;
    return (b11 << 31)
         | (b94 << 25)
         | ((uint32_t)(rs2 & 0x1F) << 20)
         | ((uint32_t)(rs1 & 0x1F) << 15)
         | ((uint32_t)(f3  & 0x07) << 12)
         | (b30 << 8)
         | (b10 << 7)
         | (op & 0x7F);
}

static uint32_t encode_U(int imm, uint8_t rd, uint8_t op)
{
    return (((uint32_t)imm & 0xFFFFF) << 12)
         | ((uint32_t)(rd & 0x1F) << 7)
         | (op & 0x7F);
}

/* J-type scrambled immediate per ISA:
 *   instr[31]    = imm[19]
 *   instr[30:21] = imm[9:0]
 *   instr[20]    = imm[10]
 *   instr[19:12] = imm[18:11]   */
static uint32_t encode_J(int imm, uint8_t rd, uint8_t op)
{
    uint32_t u    = (uint32_t)imm & 0xFFFFF;
    uint32_t b19  = (u >> 19) & 0x1;
    uint32_t b90  =  u        & 0x3FF;
    uint32_t b10  = (u >> 10) & 0x1;
    uint32_t b1811= (u >> 11) & 0xFF;
    return (b19   << 31)
         | (b90   << 21)
         | (b10   << 20)
         | (b1811 << 12)
         | ((uint32_t)(rd & 0x1F) << 7)
         | (op & 0x7F);
}

static void write_binary(FILE *out, uint32_t word)
{
    char buf[34];
    int  i;
    for (i = 0; i < 32; i++)
        buf[i] = ((word >> (31 - i)) & 1U) ? '1' : '0';
    buf[32] = '\n';
    buf[33] = '\0';
    fputs(buf, out);
}

/* ---------- pass 1: collect labels, track PC through directives ---------- */

static void pass1(FILE *in)
{
    char line[MAX_LINE_LENGTH + 1];
    int  current_pc = 0;

    while (fgets(line, sizeof(line), in)) {
        char  *p = line;
        char  *colon;
        char  *first_tok;

        /* skip UTF-8 BOM */
        if ((unsigned char)p[0] == 0xEF
         && (unsigned char)p[1] == 0xBB
         && (unsigned char)p[2] == 0xBF) {
            p += 3;
        }

        while (*p && isspace((unsigned char)*p))
            p++;
        if (*p == '#' || *p == '*' || *p == '\0')
            continue;

        /* strip end-of-line comment (# or *) */
        strip_comment(p);

        /* handle label */
        colon = strchr(p, ':');
        if (colon) {
            char  *ls = p;
            char  *le;
            size_t llen;

            *colon = '\0';
            while (isspace((unsigned char)*ls))
                ls++;
            le = colon - 1;
            while (le > ls && isspace((unsigned char)*le)) {
                *le = '\0';
                le--;
            }

            llen = strlen(ls);
            if (llen > MAX_LABEL_LENGTH)
                llen = MAX_LABEL_LENGTH;
            memcpy(labels[label_count].name, ls, llen);
            labels[label_count].name[llen] = '\0';
            labels[label_count].address    = current_pc;
            label_count++;

            p = colon + 1;
            while (*p && isspace((unsigned char)*p))
                p++;
        }
        if (*p == '\0')
            continue;

        /* look at first token to decide: directive or instruction */
        first_tok = strtok(p, ", \t\n\r=");
        if (first_tok == NULL)
            continue;
        str_lower(first_tok);

        if (strcmp(first_tok, "pc") == 0) {
            char *val_tok = strtok(NULL, ", \t\n\r=");
            int   new_pc = convert_str_to_int(val_tok);
            if (new_pc < current_pc) {
                fprintf(stderr,
                  "Error: 'pc = %d' goes backward from %d (forward-only)\n",
                  new_pc, current_pc);
                exit(1);
            }
            current_pc = new_pc;
        }
        else if (strcmp(first_tok, "dc") == 0) {
            current_pc++;
        }
        else if (strcmp(first_tok, "ds") == 0) {
            char *cnt_tok = strtok(NULL, ", \t\n\r=");
            int   cnt = convert_str_to_int(cnt_tok);
            current_pc += cnt;
        }
        else {
            /* regular instruction */
            current_pc++;
        }

        if (current_pc > MEMORY_SIZE) {
            fprintf(stderr,
              "Error: program exceeds memory size of %d words\n",
              MEMORY_SIZE);
            exit(1);
        }
    }
}

/* ---------- pass 2: encode each instruction into memory[] ---------- */

static void pass2_encode_line(char *line, int *current_pc)
{
    char     *p = line;
    char     *colon;
    char     *tok;
    char     *toks[5] = { 0 };
    int       tn = 0;
    const Instruction *ins;
    uint32_t  word = 0;
    int       rd = 0, rs1 = 0, rs2 = 0;
    int       imm = 0, offset, la;

    /* skip UTF-8 BOM */
    if ((unsigned char)p[0] == 0xEF
     && (unsigned char)p[1] == 0xBB
     && (unsigned char)p[2] == 0xBF) {
        p += 3;
    }

    while (*p && isspace((unsigned char)*p))
        p++;
    if (*p == '#' || *p == '*' || *p == '\0')
        return;

    strip_comment(p);

    colon = strchr(p, ':');
    if (colon) {
        p = colon + 1;
        while (*p && isspace((unsigned char)*p))
            p++;
    }
    if (*p == '\0')
        return;

    /* tokenize on comma / space / tab / newline / equals */
    tok = strtok(p, ", \t\n\r=");
    while (tok != NULL && tn < 5) {
        toks[tn++] = tok;
        tok = strtok(NULL, ", \t\n\r=");
    }
    if (tn == 0)
        return;

    str_lower(toks[0]);

    /* ----- directives first ----- */

    if (strcmp(toks[0], "pc") == 0) {
        *current_pc = convert_str_to_int(toks[1]);
        return;
    }

    if (strcmp(toks[0], "dc") == 0) {
        memory[*current_pc] = (uint32_t)convert_str_to_int(toks[1]);
        if (*current_pc > max_pc) max_pc = *current_pc;
        (*current_pc)++;
        return;
    }

    if (strcmp(toks[0], "ds") == 0) {
        int cnt = convert_str_to_int(toks[1]);
        int last = *current_pc + cnt - 1;
        /* memory[] is already zero-initialized; just advance and bump max_pc */
        if (last > max_pc) max_pc = last;
        *current_pc += cnt;
        return;
    }

    /* ----- otherwise a regular instruction ----- */

    ins = find_instruction(toks[0]);

    switch (ins->fmt) {

    case FMT_R:
        rd  = getRegisterNumber(toks[1]);
        rs1 = getRegisterNumber(toks[2]);
        rs2 = getRegisterNumber(toks[3]);
        word = encode_R(ins->funct7, (uint8_t)rs2, (uint8_t)rs1,
                        ins->funct3, (uint8_t)rd,  ins->opcode);
        break;

    case FMT_I:
    case FMT_I_CUSTOM:
        rd  = getRegisterNumber(toks[1]);
        rs1 = getRegisterNumber(toks[2]);
        imm = convert_str_to_int(toks[3]);
        word = encode_I(imm, (uint8_t)rs1, ins->funct3,
                        (uint8_t)rd, ins->opcode);
        break;

    case FMT_I_SHIFT:
        rd  = getRegisterNumber(toks[1]);
        rs1 = getRegisterNumber(toks[2]);
        imm = convert_str_to_int(toks[3]);          /* shamt */
        word = encode_I_shift(ins->funct7, (uint8_t)imm, (uint8_t)rs1,
                              ins->funct3, (uint8_t)rd, ins->opcode);
        break;

    case FMT_I_LOAD:
        rd = getRegisterNumber(toks[1]);
        parse_mem_operand(toks[2], &imm, &rs1);
        word = encode_I(imm, (uint8_t)rs1, ins->funct3,
                        (uint8_t)rd, ins->opcode);
        break;

    case FMT_I_JR:
        rs1 = getRegisterNumber(toks[1]);
        word = encode_I(0, (uint8_t)rs1, ins->funct3, 0, ins->opcode);
        break;

    case FMT_S:
        rs2 = getRegisterNumber(toks[1]);
        parse_mem_operand(toks[2], &imm, &rs1);
        word = encode_S(imm, (uint8_t)rs2, (uint8_t)rs1,
                        ins->funct3, ins->opcode);
        break;

    case FMT_B:
        rs1 = getRegisterNumber(toks[1]);
        rs2 = getRegisterNumber(toks[2]);
        if (is_number_token(toks[3])) {
            offset = convert_str_to_int(toks[3]);
        } else {
            la     = find_label(toks[3]);
            offset = la - *current_pc;
        }
        word = encode_B(offset, (uint8_t)rs2, (uint8_t)rs1,
                        ins->funct3, ins->opcode);
        break;

    case FMT_U:
        rd  = getRegisterNumber(toks[1]);
        imm = convert_str_to_int(toks[2]);
        word = encode_U(imm, (uint8_t)rd, ins->opcode);
        break;

    case FMT_J:
        rd = getRegisterNumber(toks[1]);
        if (is_number_token(toks[2])) {
            offset = convert_str_to_int(toks[2]);
        } else {
            la     = find_label(toks[2]);
            offset = la - *current_pc;
        }
        word = encode_J(offset, (uint8_t)rd, ins->opcode);
        break;

    case FMT_HALT:
        word = 0x0000000B;
        break;
    }

    memory[*current_pc] = word;
    if (*current_pc > max_pc) max_pc = *current_pc;
    (*current_pc)++;
}

static void pass2(FILE *in)
{
    char line[MAX_LINE_LENGTH + 1];
    int  current_pc = 0;

    while (fgets(line, sizeof(line), in))
        pass2_encode_line(line, &current_pc);
}

/* ---------- main ---------- */

int main(int argc, char *argv[])
{
    FILE *fin;
    FILE *fout;

    if (argc < 3) {
        printf("Usage: %s <input.asm> <output.bin>\n", argv[0]);
        return 1;
    }

    fin  = fopen(argv[1], "r");
    fout = fopen(argv[2], "w");

    pass1(fin);
    rewind(fin);
    pass2(fin);

    /* dump memory[0 .. max_pc] as one binary line per word */
    {
        int i;
        for (i = 0; i <= max_pc; i++)
            write_binary(fout, memory[i]);
    }

    fclose(fin);
    fclose(fout);
    return 0;
}
