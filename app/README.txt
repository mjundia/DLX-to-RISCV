RESA_RISCV
==========

    RESA_RISCV.exe      double-click to start (no Python needed)

Windows may show "Windows protected your PC" the first time, because the
.exe is not signed: click "More info", then "Run anyway".

The app runs our C programs and shows their results:
    assembler.exe   built from assembler.c
    sim.exe         built from sim.c
Both are packed inside RESA_RISCV.exe.

1. Assembler            write or open a .asm file, Assemble, Save .mem
2. Simulator            open a .mem file, Run: LED, PC, cycles, registers, memory
3. Compare with board   open the .mem file of the program on the board, pick the
                        board's COM port, Connect, press BTN1 on the board.
                        Each value (LED, PC, R0..R31) is marked same / different.
                        Close PuTTY first: only one program can use the port.

Files
    RESA_RISCV.exe  the app, ready to run
    resa_riscv.py   its source (Python, Tkinter for the window, pyserial for the port)
    resa_riscv.ico  the icon (a page with "RISCV, by M_A", in the style of RESA's icon)

Run from the source instead (needs Python and pyserial): build the two C
programs next to resa_riscv.py, then  python resa_riscv.py

Rebuild the .exe (needs gcc, and Python with pyserial and PyInstaller), from this folder:
    gcc -O2 -static -o assembler.exe ..\assembler\assembler.c
    gcc -O2 -static -o sim.exe ..\sim\sim.c
    pyinstaller --onefile --windowed --name RESA_RISCV --icon resa_riscv.ico --add-data "resa_riscv.ico;." --add-binary "assembler.exe;." --add-binary "sim.exe;." resa_riscv.py
