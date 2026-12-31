#!/usr/bin/env python3
"""
Writes a random assembly program.
Usage: python fuzz_gen.py <seed> <output.asm> [number of instructions]
The same seed always gives the same program.
"""

import random
import sys

R_MNEMS = ['add', 'sub', 'mul', 'and', 'or', 'xor', 'slt']
I_MNEMS = ['addi', 'andi', 'ori', 'xori', 'slti']
SHIFTS  = ['slli', 'srli']
C_MNEMS = ['seqi', 'snei', 'slei']


def gen(seed, n_ops):
    rng = random.Random(seed)
    lines = []

    # random start values in the registers
    for r in range(1, 30):
        if rng.random() < 0.5:
            lines.append("addi  x%d, x0, %d" % (r, rng.randint(-2048, 2047)))
        else:
            lines.append("lui   x%d, 0x%05X" % (r, rng.randint(0, 0xFFFFF)))

    # random instructions
    for _ in range(n_ops):
        rd  = rng.randint(1, 29)
        rs1 = rng.randint(0, 31)
        rs2 = rng.randint(0, 31)
        kind = rng.random()
        if kind < 0.35:
            m = rng.choice(R_MNEMS)
            lines.append("%-5s x%d, x%d, x%d" % (m, rd, rs1, rs2))
        elif kind < 0.60:
            m = rng.choice(I_MNEMS)
            lines.append("%-5s x%d, x%d, %d" % (m, rd, rs1, rng.randint(-2048, 2047)))
        elif kind < 0.72:
            m = rng.choice(SHIFTS)
            lines.append("%-5s x%d, x%d, %d" % (m, rd, rs1, rng.randint(0, 31)))
        elif kind < 0.84:
            m = rng.choice(C_MNEMS)
            lines.append("%-5s x%d, x%d, %d" % (m, rd, rs1, rng.randint(-2048, 2047)))
        elif kind < 0.90:
            imm = rng.randint(0, 0xFFFFF)
            m = rng.choice(['lui', 'auipc'])
            lines.append("%-5s x%d, 0x%05X" % (m, rd, imm))
        elif kind < 0.95:
            lines.append("sw    x%d, %d(x0)" % (rs1, 0x300 + rng.randint(0, 63)))
        else:
            lines.append("lw    x%d, %d(x0)" % (rd, 0x300 + rng.randint(0, 63)))

    # store every register in memory
    for r in range(1, 32):
        lines.append("sw    x%d, %d(x0)" % (r, 0x200 + r))

    # stop
    lines.append("halt")
    return lines


def main():
    if len(sys.argv) < 3:
        raise SystemExit("usage: python fuzz_gen.py <seed> <output.asm> [n_ops]")
    seed  = int(sys.argv[1])
    n_ops = int(sys.argv[3]) if len(sys.argv) > 3 else 200
    lines = gen(seed, n_ops)
    with open(sys.argv[2], 'w') as f:
        f.write("# random program, seed %d, %d instructions\n" % (seed, len(lines)))
        for line in lines:
            f.write("        " + line + "\n")
    print("wrote %s: %d instructions (seed %d)" % (sys.argv[2], len(lines), seed))


if __name__ == '__main__':
    main()
