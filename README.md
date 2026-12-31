# From DLX to RISC-V: a CPU on FPGA

Project 3527, School of Electrical Engineering, Tel Aviv University
Mohamad Jundia, Abed Elfattah Mansour

## 1. What we did

The computer structure lab uses the DLX processor. In this project we designed a RISC-V style processor
to replace it, wrote the software tools it needs, and ran it on an FPGA board.

The project has four parts:

1. **The CPU**, in Verilog: 28 instructions, 32 registers of 32 bits, multi-cycle (each instruction takes 4 to 6 clock cycles).
2. **An assembler**, in C: turns an assembly program into machine code.
3. **A simulator**, in C: runs the same machine code in software. It is our reference for the correct result.
4. **The board**, Digilent Cmod A7-35T: runs the CPU and sends its registers to the PC over USB.

How they work together:

```
        program.asm
             |
        assembler            our C program
             |
        program.mem          machine code
         /        \
   CPU (Verilog)   simulator (C)
         \        /
     same registers and memory?
```

We checked three requirements (the tests are defined in the ATP document in `docs/`):

| Test | Requirement | Result |
|---|---|---|
| 1 | all 28 instructions work | `selftest` passes its 45 tests, LED = `0x600D` |
| 2 | the CPU and the C simulator agree 100% | same registers, memory, cycle count, PC and LED on 10 programs |
| 3 | the design meets timing at 80 MHz | slack +0.903 ns, no failing paths |

The board runs at 12 MHz. The 80 MHz result comes from Vivado's timing analysis with a 12.5 ns clock.

## 2. The folders

| Folder | What is inside |
|---|---|
| `rtl/` | the CPU in Verilog (16 files) |
| `tb/` | the testbenches (17 files) |
| `assembler/` | our assembler and the two assembly programs |
| `sim/` | our C simulator |
| `app/` | RESA_RISCV, a window for the assembler, the simulator and the board |
| `fpga/` | `cmoda7.xdc`: the board pins and the clock |
| `bit_file_selftest/`, `bit_file_sieve/` | ready files to load on the board |
| `scripts/` | commands that run the tests and the builds |
| `docs/` | the ATP document, the project book, the presentation, and the test results in `docs/results/` |

In the main folder: `ISA_TABLE.md` is the instruction table. `selftest.mem` and `sieve.mem` are the two
programs in machine code. They stay in the main folder because the scripts look for them there.

### rtl/ - the CPU

| File | What it does |
|---|---|
| `top_cmoda7.v` | board level: buttons, LEDs, USB report |
| `top.v` | the CPU and its memory |
| `riscv.v` | the CPU: control unit + datapath |
| `controller.v`, `mainfsm.v`, `instrdec.v`, `aludec.v` | control unit: state machine and decoders |
| `datapath.v`, `alu.v`, `mul.v`, `regfile.v`, `immgen.v`, `parts.v` | datapath: ALU, multiplier, registers, immediates, muxes |
| `memory.v` | 4096 words for program and data, and the LED register at address `0xFF0` |
| `reg_dump.v`, `uart_tx.v` | send the registers to the PC over USB |

### assembler/ - the assembler and the programs

`assembler.c` reads a `.asm` file and writes a `.mem` file, one 32-bit binary word per line.

| Program | What it does | LED at the end |
|---|---|---|
| `selftest.asm` | tests all 28 instructions, the CPU checks every result by itself | `0x600D`, or the number of the test that failed |
| `sieve.asm` | Sieve of Eratosthenes: the 10 largest primes below 1000, in R10..R19 | `0x03E5` (997) |

Build and use (gcc, in a terminal):

```
gcc -O2 -o assembler.exe assembler/assembler.c
.\assembler.exe assembler/sieve.asm sieve.mem
```

### sim/ - the C simulator

`sim.c` runs a `.mem` file and writes the final memory and registers to text files. It also prints the LED,
the PC and the number of clock cycles the CPU should need.

```
gcc -O2 -o sim.exe sim/sim.c
.\sim.exe sieve.mem memout.txt regout.txt
```

### app/ - RESA_RISCV

Double-click `RESA_RISCV.exe`. It has three screens:

1. **Assembler**: write or open a `.asm` file, assemble it, save the `.mem` file.
2. **Simulator**: open a `.mem` file, run it, see the LED, PC, cycles, registers and memory.
3. **Compare with board**: puts the simulator's result next to what the board sends and marks each value same or different.

The app only shows results. The work is done by our assembler and simulator, which are packed inside it.
`resa_riscv.py` is its source code, and `app/README.txt` explains how to rebuild it.

### docs/results/ - the test results

| File | What it shows |
|---|---|
| `resa_selftest.png` | test 1: `selftest` on the board, all 34 values equal to the simulator |
| `simulator_vs_cpu.txt` | test 2: the CPU and the C simulator on 10 programs |
| `resa_sieve.png` | test 2: `sieve` on the board, all 34 values equal to the simulator |
| `timing_80MHz.png`, `timing_summary_80MHz.rpt` | test 3: timing with a 12.5 ns clock (80 MHz) |
| `timing_simulation_80MHz.txt` | test 3: `selftest` at 80 MHz with the real delays of the FPGA |
| `utilization_80MHz.rpt` | how much of the FPGA the design uses |

## 3. Running a testbench in Vivado

1. Create an RTL project for part `xc7a35tcpg236-1`.
2. Design sources: all of `rtl/`, `selftest.mem` and `sieve.mem`. Constraints: `fpga/cmoda7.xdc`. Simulation sources: all of `tb/`.
3. In Settings, Simulation, set `xsim.simulate.runtime` to `all`.
4. Right-click a testbench, Set as Top, then Run Simulation.
5. The Tcl Console prints `*** <name> PASSED ***` or `FAILED`.

| Testbench | What it checks |
|---|---|
| `tb_parts`, `tb_alu`, `tb_mul`, `tb_regfile`, `tb_immgen`, `tb_instrdec`, `tb_aludec`, `tb_mainfsm`, `tb_controller`, `tb_memory` | one block of the CPU each |
| `tb_selftest` | the whole CPU running `selftest` (test 1) |
| `tb_sieve` | the whole CPU running `sieve`; the testbench calculates the primes itself and compares |
| `tb_uart_tx`, `tb_reg_dump`, `tb_uart_dump` | the USB report |
| `tb_cmoda7_pins` | the whole board design, only through its pins |
| `tb_dump` | not a pass/fail test: saves registers and memory to files, used by `run_sim_tests.ps1` (test 2) |

The warning `$readmemb ... Not enough words` is normal: the programs are shorter than the memory.

## 4. Running on the board

The program is stored inside the bit file, so each program has its own bit file.

1. Connect the board with a micro-USB cable.
2. In Vivado: Open Hardware Manager, Open Target, Auto Connect, Program Device. Choose `selftest.bit` or `sieve.bit`.
3. Open RESA_RISCV, screen 3. Open the matching `.mem` file, choose the board's COM port and press Connect.
4. Press BTN1 on the board.

| On the board | Meaning |
|---|---|
| BTN0 | reset |
| BTN1 | start the program; press again to send the report again |
| LD0 blinking green | the board is alive |
| LD1 on | pass: the program ended with the expected LED word |
| LD2 on | fail: it ended with another LED word |
| LD2 blinking | the program did not finish within 1 second |

The report can also be read with a terminal such as PuTTY (115200 baud, 8 data bits, no parity, 1 stop bit).
Only one program can use the port at a time.

## 5. The scripts

A script runs a whole job with one command. **All of them are started from PowerShell, in the main folder**
(open the folder in File Explorer, type `powershell` in the address bar, press Enter).
None of them is typed in Vivado's Tcl Console.

| Script | Purpose | Runs with |
|---|---|---|
| `run_all.ps1` | run all the testbenches at once | Icarus Verilog, gcc |
| `run_sim_tests.ps1` | test 2: compare the CPU with the C simulator | Icarus Verilog, gcc, Python |
| `fuzz_gen.py` | makes random programs; `run_sim_tests.ps1` calls it, it is not started by hand | Python |
| `timing_80MHz.tcl` | test 3: check the timing at 80 MHz | Vivado, without its window |
| `build_board.tcl` | make a bit file with the program you choose | Vivado, without its window |

Icarus Verilog (`iverilog`, `vvp`), gcc, Python and `vivado` must be in the PATH. If Windows does not find
`vivado`, write its full path, for example `C:\Xilinx\Vivado\2023.2\bin\vivado.bat`.
Everything the scripts make goes to a folder named `build/`, which can be deleted.

**run_all.ps1** - use it after any change in the Verilog. It builds the assembler, assembles both programs and
runs 16 testbenches.

```
powershell -ExecutionPolicy Bypass -File scripts\run_all.ps1
```
Expected last line: `ALL 16 TESTBENCHES PASSED`

**run_sim_tests.ps1** - use it to show that the CPU and the C simulator agree. It runs `selftest`, `sieve` and
8 random programs on both, and compares all registers, all memory, the cycle count, the PC and the LED.

```
powershell -ExecutionPolicy Bypass -File scripts\run_sim_tests.ps1
```
Expected last line: `C SIMULATOR AND RTL IDENTICAL ON ALL 10 PROGRAMS`

**timing_80MHz.tcl** - use it to repeat the timing test. It builds the design with a 12.5 ns clock and writes the
reports to `build/timing_80MHz/`.

```
vivado -mode batch -source scripts/timing_80MHz.tcl
```
Expected in `result_80MHz.txt`: a positive WNS and 0 failing paths

**build_board.tcl** - use it to put a program on the board without editing the Verilog. Give it the program name.

```
vivado -mode batch -source scripts/build_board.tcl -tclargs selftest
vivado -mode batch -source scripts/build_board.tcl -tclargs sieve
```
Expected near the end: `BOARD BUILD DONE`. The file is `build/board_<program>/<program>.bit`.

For a new program, put its `.mem` file in the main folder and add the LED word it ends with (the simulator shows it):

```
vivado -mode batch -source scripts/build_board.tcl -tclargs myprog 0037
```

## 6. Differences from standard RISC-V

* The memory is addressed in words, not bytes: the next instruction is at PC + 1, and branch and jump offsets are in words.
* `seqi`, `snei`, `slei` and `halt` are not standard RISC-V instructions. We added them in the style of the DLX.
* A program shows its result by writing to address `0xFF0`, the LED register.
