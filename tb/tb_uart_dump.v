//==============================================================================
// tb_uart_dump.v  --  Testbench for the UART report (top_cmoda7 + reg_dump)
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Runs selftest.mem through the board wrapper, decodes every UART report and
// compares it with the LED word, PC and registers read from inside the CPU.
// Covers READY, PASS, FAIL, TIMEOUT and RUNNING, the BTN1 guard time, reset
// during a report, a register that changes while it is printed, and every
// hex digit.  UART_DIV is 8 here, so a report takes about 43,000 cycles.
//==============================================================================

`timescale 1ns / 1ps

module tb_uart_dump;

    parameter        UART_DIV    = 8;
    parameter [23:0] TIMEOUT     = 24'd8000;
    parameter [23:0] GUARD       = 24'd400;
    parameter [23:0] READY_DELAY = 24'd300;

    localparam CODE_WORDS = 220;                   // selftest image size
    localparam MAXCYC     = 20000;
    localparam REPORT_CYC = 540 * (10 * UART_DIV + 2);   // longer than one report

    localparam [31:0] W_HALT    = 32'h0000000B;
    localparam [31:0] W_LOOP    = 32'h00000063;   // beq x0, x0, +0
    localparam [31:0] W_BACK1   = 32'hFE000FE3;   // beq x0, x0, -1  (word offset)
    localparam [31:0] W_ADDI5   = 32'h00128293;   // addi x5, x5, 1
    localparam [31:0] W_T12_EXP = 32'h01700413;   // addi x8, x0, 23
    localparam [31:0] W_T12_BAD = 32'h01800413;   // addi x8, x0, 24

    // selftest's final state (same table as in tb_cmoda7_pins)
    localparam [31:0] GOLDEN_PC  = 32'h000000d7;  // 215: one past the halt
    function [31:0] golden;
        input integer i;
        case (i)
            5:  golden = 32'h0000600d;
            6:  golden = 32'h00000110;
            7:  golden = 32'h000000de;
            8:  golden = 32'h000000de;
            9:  golden = 32'h00001003;
            26: golden = 32'h0000001d;
            27: golden = 32'h00000037;
            30: golden = 32'h00000ff0;
            default: golden = 32'h00000000;
        endcase
    endfunction

    reg  clk = 1'b0, btn0 = 1'b0, btn1 = 1'b0;
    wire ld1, ld2, ld0_r, ld0_g, ld0_b, txd;

    always #41.665 clk = ~clk;                     // 12 MHz

    top_cmoda7 #(.PROGRAM("selftest.mem"), .TIMEOUT_CYCLES(TIMEOUT),
                 .GUARD_CYCLES(GUARD), .READY_DELAY_CYCLES(READY_DELAY),
                 .UART_DIV(UART_DIV))
        dut(.clk(clk), .btn0(btn0), .btn1(btn1), .ld1(ld1), .ld2(ld2),
            .ld0_r(ld0_r), .ld0_g(ld0_g), .ld0_b(ld0_b), .uart_txd(txd));

    // second copy with default parameters, to check the board values
    wire ld1_def, ld2_def, r_def, g_def, b_def, txd_def;
    top_cmoda7 dut_def(.clk(clk), .btn0(1'b0), .btn1(1'b0), .ld1(ld1_def), .ld2(ld2_def),
                       .ld0_r(r_def), .ld0_g(g_def), .ld0_b(b_def), .uart_txd(txd_def));

    //--------------------------------------------------------- UART receiver
    reg [7:0]  rx_buf [0:16383];
    reg [31:0] snap5  [0:16383];                   // x5 when each start bit began
    integer    rx_n = 0, rx_bad = 0, x_seen = 0, rb;
    reg [7:0]  rx_sh;

    // inside a report, characters are 10 bits + 2 cycles apart, so the
    // spacing checks the bit period
    integer    cyc = 0, t_prev = -1000000, spacing_n = 0, spacing_bad = 0;
    reg        new_report;                         // the previous four were CR LF CR LF
    always @(negedge clk) cyc = cyc + 1;

    always begin
        @(negedge txd);
        if (txd === 1'b0) begin                    // a real start bit, not X
            snap5[rx_n] = dut.u_top.u_cpu.u_d.u_rf.rf[5];
            // the first character of a report is not timed
            new_report = (rx_n >= 4) && (rx_buf[rx_n-4] == 8'h0D) && (rx_buf[rx_n-3] == 8'h0A) &&
                         (rx_buf[rx_n-2] == 8'h0D) && (rx_buf[rx_n-1] == 8'h0A);
            if (!new_report && cyc - t_prev < 12 * UART_DIV) begin
                spacing_n = spacing_n + 1;
                if (cyc - t_prev != 10 * UART_DIV + 2) begin
                    if (spacing_bad == 0)
                        $display("  FAIL character spacing: %0d cycles before character %0d, expected %0d",
                                 cyc - t_prev, rx_n, 10 * UART_DIV + 2);
                    spacing_bad = spacing_bad + 1;
                end
            end
            t_prev = cyc;
            repeat (UART_DIV / 2) @(negedge clk);  // middle of the start bit
            if (txd !== 1'b0) rx_bad = rx_bad + 1;
            for (rb = 0; rb < 8; rb = rb + 1) begin
                repeat (UART_DIV) @(negedge clk);
                rx_sh = {txd, rx_sh[7:1]};
            end
            repeat (UART_DIV) @(negedge clk);
            if (txd !== 1'b1) rx_bad = rx_bad + 1; // stop bit
            rx_buf[rx_n] = rx_sh;
            rx_n = rx_n + 1;
        end
    end

    reg armed = 1'b0;                              // count X only after power-up
    always @(negedge clk)
        if (armed && txd !== 1'b0 && txd !== 1'b1) x_seen = x_seen + 1;

    //---------------------------------------------------------------- checks
    integer errors = 0, checks = 0, rp = 0;        // rp: read pointer into rx_buf
    integer cycles, k, found, idx, i, n;
    reg [31:0] saved;

    task chk;
        input [8*48:1] name;
        input [31:0]   got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %h expected %h", name, got, exp);
            end
        end
    endtask

    task wait_cyc;
        input integer c;
        begin repeat (c) @(negedge clk); end
    endtask

    task press_btn1;
        begin btn1 = 1'b1; wait_cyc(5); btn1 = 1'b0; wait_cyc(5); end
    endtask

    task press_reset;
        begin btn0 = 1'b1; wait_cyc(5); btn0 = 1'b0; wait_cyc(5); end
    endtask

    task wait_halt;
        begin
            cycles = 0;
            while (dut.halted !== 1'b1 && cycles < MAXCYC) begin
                @(negedge clk);
                cycles = cycles + 1;
            end
        end
    endtask

    // locate a word in the selftest code; `found` is the number of matches
    task find_word;
        input [31:0] w;
        begin
            found = 0; idx = -1;
            for (k = 0; k < CODE_WORDS; k = k + 1)
                if (dut.u_top.u_mem.ram[k] === w) begin
                    if (found == 0) idx = k;
                    found = found + 1;
                end
        end
    endtask

    //------------------------------------------------------- report decoding
    task exp_char;                                 // the next character is c
        input [8*48:1] what;
        input [7:0]    c;
        begin
            checks = checks + 1;
            if (rx_buf[rp] !== c) begin
                errors = errors + 1;
                $display("  FAIL %0s: character %0d is %h, expected %h", what, rp, rx_buf[rp], c);
            end
            rp = rp + 1;
        end
    endtask

    task exp_str;                                  // the first len characters of s
        input [8*48:1] what;
        input [8*8:1]  s;
        input integer  len;
        integer j;
        begin
            for (j = 0; j < len; j = j + 1) exp_char(what, s[8*(len-j) -: 8]);
        end
    endtask

    task exp_eol;
        begin exp_char("CR", 8'h0D); exp_char("LF", 8'h0A); end
    endtask

    task exp_regname;                              // "R5:  " or "R10: "
        input integer n;
        begin
            exp_char("register name", "R");
            if (n < 10) begin
                exp_char("register digit", 8'h30 + n);
                exp_char("register colon", ":");
                exp_char("register space", " ");
                exp_char("register space", " ");
            end
            else begin
                exp_char("register tens",  8'h30 + n / 10);
                exp_char("register ones",  8'h30 + n % 10);
                exp_char("register colon", ":");
                exp_char("register space", " ");
            end
        end
    endtask

    task parse_hex;                                // nd lower-case hex digits
        input  integer nd;
        output [31:0]  v;
        integer j;
        reg [7:0] c, d;
        begin
            v = 32'd0;
            for (j = 0; j < nd; j = j + 1) begin
                c = rx_buf[rp];
                checks = checks + 1;
                d = 8'h00;
                if (c >= "0" && c <= "9")      d = c - 8'h30;
                else if (c >= "a" && c <= "f") d = c - 8'h57;
                else begin
                    errors = errors + 1;
                    $display("  FAIL hex digit: character %0d is %h, not 0-9 or a-f", rp, c);
                end
                v = {v[27:0], d[3:0]};
                rp = rp + 1;
            end
        end
    endtask

    // one whole report
    //   mode 0: layout only (CPU still running)
    //   mode 1: LED, PC in [e_pc, e_pc_hi], registers = register file
    //   mode 2: as 1, but x5 is counting: R5 must be x5 from the line start
    task exp_report;
        input [8*8:1]  word;
        input integer  wlen;
        input [1:0]    mode;
        input [15:0]   e_led;
        input [31:0]   e_pc, e_pc_hi;
        integer total, j, c, k0;
        reg [31:0] r, s;
        begin
            total = 8 + wlen + 2 + 11 + 15 + 32 * 15 + 2;
            c = 0;
            while (rx_n < rp + total && c < 2 * REPORT_CYC + READY_DELAY) begin @(negedge clk); c = c + 1; end
            checks = checks + 1;
            if (rx_n < rp + total) begin
                errors = errors + 1;
                $display("  FAIL %0s report: %0d of %0d characters arrived", word, rx_n - rp, total);
                rp = rx_n;
            end
            else begin
                exp_str("STATUS prefix", "STATUS: ", 8);
                exp_str("STATUS word", word, wlen);
                exp_eol;
                exp_str("LED prefix", "LED: ", 5);
                parse_hex(4, r);
                if (mode != 2'd0) chk("LED line", r, e_led);
                exp_eol;
                exp_str("PC prefix", "PC:  ", 5);
                parse_hex(8, r);
                if (mode != 2'd0) begin
                    checks = checks + 1;
                    if (r < e_pc || r > e_pc_hi) begin
                        errors = errors + 1;
                        $display("  FAIL PC line: %h expected %h .. %h", r, e_pc, e_pc_hi);
                    end
                end
                exp_eol;
                for (j = 0; j < 32; j = j + 1) begin
                    k0 = rp;                       // index of this line's 'R'
                    exp_regname(j);
                    parse_hex(8, r);
                    if (mode == 2'd2 && j == 5) begin
                        // x5 is copied just after the previous LF starts,
                        // so allow a small difference
                        s = snap5[k0 - 1];
                        checks = checks + 1;
                        if (r < s - 32'd1 || r > s + 32'd2) begin
                            errors = errors + 1;
                            $display("  FAIL R5 line while counting: %h, x5 was %h when the line began", r, s);
                        end
                    end
                    else if (mode != 2'd0) begin
                        checks = checks + 1;
                        if (r !== dut.u_top.u_cpu.u_d.u_rf.rf[j]) begin
                            errors = errors + 1;
                            $display("  FAIL R%0d line: %h expected %h", j, r, dut.u_top.u_cpu.u_d.u_rf.rf[j]);
                        end
                    end
                    exp_eol;
                end
                exp_eol;                           // the empty line
            end
        end
    endtask

    //------------------------------------------------------------------ run
    initial begin
        $display("=== tb_uart_dump  (UART report, selftest.mem, UART_DIV=%0d) ===", UART_DIV);

        //------------------------------------------ 1. power-up: READY, all zero
        wait_cyc(2);
        armed = 1'b1;
        chk("power-up: line idle high",          txd, 1'b1);

        // the values the board is built with
        chk("board value: UART_DIV 104",         dut_def.UART_DIV, 104);
        chk("board value: CLKS_PER_BIT 104",     dut_def.u_uart.CLKS_PER_BIT, 104);
        chk("board value: timeout 1 s",          dut_def.TIMEOUT_CYCLES, 24'd12_000_000);
        chk("board value: guard 100 ms",         dut_def.GUARD_CYCLES, 24'd1_200_000);
        chk("board value: READY delay 20 ms",    dut_def.READY_DELAY_CYCLES, 24'd240_000);
        chk("board value: reg_dump READY_DELAY", dut_def.u_dump.READY_DELAY, 24'd240_000);
        chk("board value: PASS_WORD 600D",       dut_def.PASS_WORD, 16'h600D);
        wait_cyc(READY_DELAY - 100);
        chk("power-up: quiet until the delay",   rx_n, 0);
        exp_report("READY", 5, 2'd1, 16'h0000, 32'd0, 32'd0);
        chk("power-up: FSM waits in INIT",       dut.u_top.state_dbg, 4'd0);
        chk("power-up: LEDs off",                {ld1, ld2}, 2'b00);
        wait_cyc(REPORT_CYC);
        chk("power-up: nothing more printed",    rx_n, rp);

        //------------------------------------ 2. BTN1, bouncing: one PASS report
        repeat (6) begin btn1 = ~btn1; wait_cyc(3); end      // ends released
        wait_halt;
        chk("run 1: reached HALT",               dut.halted, 1'b1);
        chk("run 1: LED word",                   dut.led_word, 16'h600D);
        chk("run 1: PC one past the halt",       dut.u_top.pc_dbg, GOLDEN_PC);
        exp_report("PASS", 4, 2'd1, 16'h600D, GOLDEN_PC, GOLDEN_PC);
        chk("run 1: LD1 on, LD2 off",            {ld1, ld2}, 2'b10);
        for (i = 0; i < 32; i = i + 1)
            chk("run 1: register matches the golden table",
                dut.u_top.u_cpu.u_d.u_rf.rf[i], golden(i));
        wait_cyc(REPORT_CYC);
        chk("run 1: no second report",           rx_n, rp);

        //-------------------------------------------- 3. BTN1 again: PASS again
        // a press counts only GUARD cycles after the last one; at the board
        // values (100 ms) the report is shorter than that, so wait it out
        wait_cyc(GUARD);
        press_btn1;
        exp_report("PASS", 4, 2'd1, 16'h600D, GOLDEN_PC, GOLDEN_PC);
        wait_cyc(REPORT_CYC);
        chk("print now: exactly one report",     rx_n, rp);

        //------------------------------- 4. the guard: a press inside it is ignored
        wait_cyc(GUARD);                                     // previous guard over
        press_btn1;                                          // counted
        wait_cyc(GUARD / 2);
        press_btn1;                                          // inside the guard: ignored
        wait_cyc(GUARD + 20);                                // its guard has run out
        press_btn1;                                          // counted
        exp_report("PASS", 4, 2'd1, 16'h600D, GOLDEN_PC, GOLDEN_PC);
        exp_report("PASS", 4, 2'd1, 16'h600D, GOLDEN_PC, GOLDEN_PC);
        wait_cyc(REPORT_CYC);
        chk("guard: two reports, not three",     rx_n, rp);

        // long hold past the guard, then a bouncing release: one report
        wait_cyc(GUARD);
        btn1 = 1'b1;                                         // press: counted
        wait_cyc(GUARD + 100);                               // held past the guard
        repeat (5) begin btn1 = ~btn1; wait_cyc(3); end      // release flicker, ends low
        exp_report("PASS", 4, 2'd1, 16'h600D, GOLDEN_PC, GOLDEN_PC);
        wait_cyc(REPORT_CYC);
        chk("long hold: one report, not two",    rx_n, rp);

        //--------------------------------------- 5. reset: READY, registers dirty
        press_reset;
        exp_report("READY", 5, 2'd1, 16'h0000, 32'd0, 32'd0);
        chk("reset: R5 still holds 600d",        dut.u_top.u_cpu.u_d.u_rf.rf[5], 32'h600D);
        chk("reset: LEDs off",                   {ld1, ld2}, 2'b00);
        chk("reset: FSM in INIT",                dut.u_top.state_dbg, 4'd0);
        wait_cyc(REPORT_CYC);
        chk("reset: nothing more printed",       rx_n, rp);

        // bouncing BTN0: three reset pulses, one READY after the delay
        repeat (6) begin btn0 = ~btn0; wait_cyc(40); end     // ends released
        wait_cyc(READY_DELAY - 100);
        chk("reset flicker: quiet until the delay", rx_n, rp);
        exp_report("READY", 5, 2'd1, 16'h0000, 32'd0, 32'd0);
        wait_cyc(REPORT_CYC);
        chk("reset flicker: one READY, no fragments", rx_n, rp);

        //------------------------------------------ 6. wrong expected value: FAIL
        find_word(W_T12_EXP);
        chk("patch: test 12 expected value unique", found, 1);
        dut.u_top.u_mem.ram[idx] = W_T12_BAD;
        press_btn1;
        wait_halt;
        chk("bad expected: reached HALT",        dut.halted, 1'b1);
        chk("bad expected: LED word = 12",       dut.led_word, 16'd12);
        exp_report("FAIL", 4, 2'd1, 16'h000C, dut.u_top.pc_dbg, dut.u_top.pc_dbg);
        chk("bad expected: LD2 on",              {ld1, ld2}, 2'b01);
        dut.u_top.u_mem.ram[idx] = W_T12_EXP;
        wait_cyc(REPORT_CYC);
        chk("bad expected: one report",          rx_n, rp);

        //--------------------------- 7. BTN1 during the READY report: PASS follows
        press_reset;
        wait_cyc(20);
        press_btn1;                                          // runs while READY prints
        wait_halt;
        chk("during READY: halted",              dut.halted, 1'b1);
        exp_report("READY", 5, 2'd0, 16'h0000, 32'd0, 32'd0);   // layout only
        exp_report("PASS", 4, 2'd1, 16'h600D, GOLDEN_PC, GOLDEN_PC);
        wait_cyc(REPORT_CYC);
        chk("during READY: nothing more",        rx_n, rp);

        //----------------------------- 8. loop forever: TIMEOUT, RUNNING, then PASS
        press_reset;
        exp_report("READY", 5, 2'd1, 16'h0000, 32'd0, 32'd0);
        find_word(W_HALT);
        chk("patch: PASS and FAIL halts",        found, 2);
        dut.u_top.u_mem.ram[idx] = W_LOOP;                   // first halt = PASS block
        press_btn1;
        wait_cyc(TIMEOUT + 200);
        chk("loop: not halted",                  dut.halted, 1'b0);
        chk("loop: 0x600D written",              dut.led_word, 16'h600D);
        exp_report("TIMEOUT", 7, 2'd1, 16'h600D, idx, idx + 1);
        wait_cyc(REPORT_CYC);
        chk("loop: TIMEOUT reported once",       rx_n, rp);
        press_btn1;
        exp_report("RUNNING", 7, 2'd1, 16'h600D, idx, idx + 1);
        chk("loop: still not halted",            dut.halted, 1'b0);
        dut.u_top.u_mem.ram[idx] = W_HALT;                   // the next fetch halts
        wait_halt;
        chk("halt restored: reached HALT",       dut.halted, 1'b1);
        chk("halt restored: PC = loop + 1",      dut.u_top.pc_dbg, idx + 1);
        exp_report("PASS", 4, 2'd1, 16'h600D, idx + 1, idx + 1);
        chk("halt restored: LD1 on",             {ld1, ld2}, 2'b10);
        wait_cyc(REPORT_CYC);
        chk("halt restored: one report",         rx_n, rp);

        //------------------------ 9. counting loop: every line is one real value
        press_reset;
        exp_report("READY", 5, 2'd1, 16'h0000, 32'd0, 32'd0);
        saved = dut.u_top.u_mem.ram[idx + 1];
        dut.u_top.u_mem.ram[idx]     = W_ADDI5;              // the PASS halt -> x5++
        dut.u_top.u_mem.ram[idx + 1] = W_BACK1;              // FAIL's first word -> back
        press_btn1;
        wait_cyc(TIMEOUT + 200);
        chk("counting: not halted",              dut.halted, 1'b0);
        chk("counting: x5 has moved on",         (dut.u_top.u_cpu.u_d.u_rf.rf[5] > 32'h600D), 1'b1);
        exp_report("TIMEOUT", 7, 2'd2, 16'h600D, idx, idx + 2);
        press_btn1;
        exp_report("RUNNING", 7, 2'd2, 16'h600D, idx, idx + 2);
        dut.u_top.u_mem.ram[idx] = W_HALT;                   // the next fetch of idx halts
        wait_halt;
        chk("counting: halts once restored",     dut.halted, 1'b1);
        dut.u_top.u_mem.ram[idx + 1] = saved;
        exp_report("PASS", 4, 2'd1, 16'h600D, idx + 1, idx + 1);
        wait_cyc(REPORT_CYC);
        chk("counting: nothing more",            rx_n, rp);

        //----------------------------------- 10. reset in the middle of a report
        press_btn1;                                          // halted: PASS starts
        wait_cyc(30 * (10 * UART_DIV + 2));                  // about 30 characters out
        chk("mid-report: some of it sent",       (rx_n > rp), 1'b1);
        n = rx_n - rp;                                       // sent so far
        press_reset;                                         // cut short; READY follows
        wait_cyc(READY_DELAY + REPORT_CYC + 2000);
        // up to 2 more characters after the reset, then READY (523 characters)
        chk("mid-report reset: cut short",       (rx_n - rp >= n + 523 && rx_n - rp <= n + 2 + 523), 1'b1);
        rp = rx_n - 523;                                     // the last 523 characters
        exp_report("READY", 5, 2'd1, 16'h0000, 32'd0, 32'd0);
        wait_cyc(REPORT_CYC);
        chk("mid-report reset: nothing more",    rx_n, rp);

        //------------------------ 11. every register and every digit, via READY
        // selftest leaves many registers at zero, so fill the register file
        // with patterns that use every hex digit and print it with READY
        for (i = 1; i < 32; i = i + 1)
            dut.u_top.u_cpu.u_d.u_rf.rf[i] = 32'h0123_4567 + i * 32'h1111_1111;
        press_reset;
        exp_report("READY", 5, 2'd1, 16'h0000, 32'd0, 32'd0);
        wait_cyc(REPORT_CYC);
        chk("patterns: one report",              rx_n, rp);

        //-------------------------------------------------------- 12. the line
        chk("line never X",                      x_seen, 0);
        chk("no framing errors",                 rx_bad, 0);
        chk("characters measured for spacing",   (spacing_n > 9000), 1'b1);
        chk("character spacing = bit period",    spacing_bad, 0);
        chk("line idle high at the end",         txd, 1'b1);

        $display("--- tb_uart_dump: %0d checks, %0d failures, %0d characters received ---",
                 checks, errors, rx_n);
        if (errors == 0) $display("*** tb_uart_dump PASSED ***");
        else             $display("*** tb_uart_dump FAILED ***");
        $finish;
    end

endmodule
