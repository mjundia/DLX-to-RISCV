# sieve.asm -- Sieve of Eratosthenes: the 10 largest primes below N.
# N at 0x200, array at 0x400, primes at 0x201..0x20A and in R10..R19.
# LED = the largest prime.  N = 1000 gives 937 .. 997.

        addi x1, x0, 1000       # N
        sw   x1, 512(x0)
        lw   x1, 512(x0)
        addi x26, x0, 1024      # array base 0x400
        addi x20, x0, 1
        addi x21, x0, 10
        addi x30, x0, 255
        slli x30, x30, 4        # x30 = 0xFF0 (LED)

# mark every number as prime
        addi x2, x0, 2          # i = 2
INIT:   bge  x2, x1, SIEVE
        add  x3, x26, x2
        sw   x20, 0(x3)
        addi x2, x2, 1
        beq  x0, x0, INIT

# cross out the multiples of every prime
SIEVE:  addi x4, x0, 2          # p = 2
P_LOOP: bge  x4, x1, EXTRACT
        add  x3, x26, x4
        lw   x5, 0(x3)
        beq  x5, x0, P_NEXT
        add  x6, x4, x4         # j = 2p
J_LOOP: bge  x6, x1, P_NEXT
        add  x3, x26, x6
        sw   x0, 0(x3)
        add  x6, x6, x4
        beq  x0, x0, J_LOOP
P_NEXT: addi x4, x4, 1
        beq  x0, x0, P_LOOP

# take the 10 largest, from N-1 down
EXTRACT: addi x7, x1, -1        # k = N-1
        addi x8, x0, 0          # count
        addi x9, x0, 522        # output address 0x20A
K_LOOP: slti x18, x7, 2
        bne  x18, x0, REPORT
        beq  x8, x21, REPORT
        add  x3, x26, x7
        lw   x5, 0(x3)
        beq  x5, x0, K_NEXT
        sw   x7, 0(x9)
        addi x9, x9, -1
        addi x8, x8, 1
K_NEXT: addi x7, x7, -1
        beq  x0, x0, K_LOOP

# copy the primes to R10..R19, largest to the LED
REPORT: lw   x10, 513(x0)
        lw   x11, 514(x0)
        lw   x12, 515(x0)
        lw   x13, 516(x0)
        lw   x14, 517(x0)
        lw   x15, 518(x0)
        lw   x16, 519(x0)
        lw   x17, 520(x0)
        lw   x18, 521(x0)
        lw   x19, 522(x0)
        sw   x19, 0(x30)
        halt
