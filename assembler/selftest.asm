# selftest.asm -- tests all 28 instructions (45 tests), the CPU checks each result.
# Pass: LED = 0x600D.  Fail: LED = number of the failing test.
# x1 = test number, x30 = LED address (0xFF0)

        addi x30, x0, 255
        slli x30, x30, 4        # x30 = 0xFF0

# 1: beq taken
        addi x1, x0, 1
        beq  x0, x0, T2
        jal  x31, FAIL

# 2: beq not taken
T2:     addi x1, x0, 2
        addi x5, x0, 1
        beq  x5, x0, FAIL

# 3: bne taken
        addi x1, x0, 3
        bne  x5, x0, T4
        jal  x31, FAIL

# 4: bne not taken
T4:     addi x1, x0, 4
        bne  x0, x0, FAIL

# 5: blt taken (-1 < 0, signed)
        addi x1, x0, 5
        addi x5, x0, -1
        blt  x5, x0, T6
        jal  x31, FAIL

# 6: blt not taken
T6:     addi x1, x0, 6
        blt  x0, x5, FAIL

# 7: bge taken (0 >= -1, signed)
        addi x1, x0, 7
        bge  x0, x5, T8
        jal  x31, FAIL

# 8: bge not taken
T8:     addi x1, x0, 8
        bge  x5, x0, FAIL

# 9: backward branch taken
        addi x1, x0, 9
        addi x27, x0, 0
        jal  x26, T9B
T9A:    addi x27, x0, 55
        jal  x26, T9C
        jal  x31, FAIL
T9B:    beq  x0, x0, T9A        # backward branch
        jal  x31, FAIL
T9C:    addi x5, x0, 55
        bne  x27, x5, FAIL

# 10: jal link = PC+1
        addi x1, x0, 10
        jal  x5, J1
J1:     jal  x6, J2
J2:     sub  x7, x6, x5
        addi x8, x0, 1
        bne  x7, x8, FAIL

# 11: jr to a computed address
        addi x1, x0, 11
        jal  x5, K1
K1:     addi x6, x5, 3
        jr   x6
        jal  x31, FAIL          # skipped by jr
        addi x9, x0, 7

# 12: add
        addi x1, x0, 12
        addi x5, x0, 10
        addi x6, x0, 13
        add  x7, x5, x6
        addi x8, x0, 23
        bne  x7, x8, FAIL

# 13: sub, negative result
        addi x1, x0, 13
        sub  x7, x5, x6
        addi x8, x0, -3
        bne  x7, x8, FAIL

# 14: mul signed (7 * -6)
        addi x1, x0, 14
        addi x5, x0, 7
        addi x6, x0, -6
        mul  x7, x5, x6
        addi x8, x0, -42
        bne  x7, x8, FAIL

# 15: mul keeps the low 32 bits
        addi x1, x0, 15
        lui  x5, 0x10
        mul  x7, x5, x5
        bne  x7, x0, FAIL

# 16, 17, 18: and, or, xor
        addi x1, x0, 16
        addi x5, x0, 12
        addi x6, x0, 10
        and  x7, x5, x6
        addi x8, x0, 8
        bne  x7, x8, FAIL
        addi x1, x0, 17
        or   x7, x5, x6
        addi x8, x0, 14
        bne  x7, x8, FAIL
        addi x1, x0, 18
        xor  x7, x5, x6
        addi x8, x0, 6
        bne  x7, x8, FAIL

# 19, 20: slt signed
        addi x1, x0, 19
        addi x5, x0, -3
        addi x6, x0, 2
        slt  x7, x5, x6
        addi x8, x0, 1
        bne  x7, x8, FAIL
        addi x1, x0, 20
        slt  x7, x6, x5
        bne  x7, x0, FAIL

# 21: addi immediate limits
        addi x1, x0, 21
        addi x7, x0, -2048
        addi x7, x7, 2047
        addi x7, x7, 1
        bne  x7, x0, FAIL

# 22, 23, 24: andi, ori, xori
        addi x1, x0, 22
        addi x5, x0, 252
        andi x7, x5, 15
        addi x8, x0, 12
        bne  x7, x8, FAIL
        addi x1, x0, 23
        addi x5, x0, 240
        ori  x7, x5, 10
        addi x8, x0, 250
        bne  x7, x8, FAIL
        addi x1, x0, 24
        addi x5, x0, 255
        xori x7, x5, 15
        addi x8, x0, 240
        bne  x7, x8, FAIL

# 25, 26: slti signed
        addi x1, x0, 25
        addi x5, x0, -5
        slti x7, x5, -4
        addi x8, x0, 1
        bne  x7, x8, FAIL
        addi x1, x0, 26
        addi x5, x0, 5
        slti x7, x5, -4
        bne  x7, x0, FAIL

# 27: slli
        addi x1, x0, 27
        addi x5, x0, 3
        slli x7, x5, 4
        addi x8, x0, 48
        bne  x7, x8, FAIL

# 28: slli into the sign bit
        addi x1, x0, 28
        addi x5, x0, 1
        slli x7, x5, 31
        lui  x8, 0x80000
        bne  x7, x8, FAIL

# 29: srli is logical
        addi x1, x0, 29
        addi x5, x0, -1
        srli x7, x5, 28
        addi x8, x0, 15
        bne  x7, x8, FAIL

# 30: srli by 31
        addi x1, x0, 30
        lui  x5, 0x80000
        srli x7, x5, 31
        addi x8, x0, 1
        bne  x7, x8, FAIL

# 31, 32: seqi
        addi x1, x0, 31
        addi x5, x0, 10
        seqi x7, x5, 10
        addi x8, x0, 1
        bne  x7, x8, FAIL
        addi x1, x0, 32
        seqi x7, x5, 11
        bne  x7, x0, FAIL

# 33, 34: snei
        addi x1, x0, 33
        snei x7, x5, 11
        addi x8, x0, 1
        bne  x7, x8, FAIL
        addi x1, x0, 34
        snei x7, x5, 10
        bne  x7, x0, FAIL

# 35, 36, 37: slei signed
        addi x1, x0, 35
        addi x5, x0, -3
        slei x7, x5, -3
        addi x8, x0, 1
        bne  x7, x8, FAIL
        addi x1, x0, 36
        addi x5, x0, 2
        slei x7, x5, -3
        bne  x7, x0, FAIL
        addi x1, x0, 37
        addi x5, x0, -4
        slei x7, x5, -3
        addi x8, x0, 1
        bne  x7, x8, FAIL

# 38: lui
        addi x1, x0, 38
        lui  x7, 0x1
        addi x5, x0, 1
        slli x8, x5, 12
        bne  x7, x8, FAIL

# 39: auipc 0 = its own address
        addi x1, x0, 39
        jal  x5, A1
A1:     auipc x7, 0
        bne  x7, x5, FAIL

# 40: auipc with offset (3 words after A1)
        addi x1, x0, 40
        auipc x8, 0x1
        sub  x9, x8, x7
        lui  x5, 0x1
        addi x5, x5, 3
        bne  x9, x5, FAIL

# 41: sw / lw
        addi x1, x0, 41
        lui  x5, 0x12345
        ori  x5, x5, 0x678
        addi x6, x0, 256
        sw   x5, 0(x6)
        lw   x7, 0(x6)
        bne  x7, x5, FAIL

# 42: negative offset
        addi x1, x0, 42
        addi x6, x0, 272
        addi x5, x0, -1234
        sw   x5, -8(x6)
        lw   x8, 264(x0)
        bne  x8, x5, FAIL

# 43, 44: neighbouring words
        addi x1, x0, 43
        addi x5, x0, 111
        addi x8, x0, 222
        sw   x5, 4(x6)
        sw   x8, 5(x6)
        lw   x7, 4(x6)
        bne  x7, x5, FAIL
        addi x1, x0, 44
        lw   x7, 5(x6)
        bne  x7, x8, FAIL

# 45: R0 stays 0
        addi x1, x0, 45
        addi x0, x0, 99
        seqi x5, x0, 0
        beq  x5, x0, FAIL

# all passed
PASS:   addi x1, x0, 0
        lui  x5, 0x6
        ori  x5, x5, 13         # 0x600D
        sw   x5, 0(x30)         # LED
        sw   x5, 511(x0)
        halt

# a test failed: LED = test number
FAIL:   sw   x1, 0(x30)
        sw   x1, 511(x0)
        addi x2, x0, -1
        sw   x2, 510(x0)
        halt
