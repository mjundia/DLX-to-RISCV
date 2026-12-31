//==============================================================================
// tb_cmoda7_pins.v  --  Testbench for the Cmod A7 design, pins only
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Uses only the top-level pins and default parameters, so it also runs on the
// Vivado post-synthesis and post-implementation netlists.  Needs selftest.mem.
// Checks the LEDs, the run time (1000 cycles) and the READY and PASS UART
// reports at the real 104 clocks per bit, before and after a BTN0 reset.
//==============================================================================

`timescale 1ns / 1ps

module tb_cmoda7_pins;

    localparam UART_DIV    = 104;
    localparam REPORT_CYC  = 540 * (10 * UART_DIV + 2);  // longer than one report
    localparam READY_DELAY = 240000;                     // the wrapper's READY_DELAY_CYCLES

    // selftest's final state (tb_uart_dump checks this table on the RTL)
    localparam [31:0] GOLDEN_PC  = 32'h000000d7;         // 215: one past the halt
    localparam [15:0] GOLDEN_LED = 16'h600d;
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

    // half clock period in ps: 41665 = 12 MHz, 6250 = 80 MHz (timing sim);
    // the checks count clock cycles, so nothing else changes
    parameter integer HALF_PS = 41665;
    always #(HALF_PS * 0.001) clk = ~clk;

    // extra cycles before LD1 shows on its pin in a timing netlist: 0 at
    // 12 MHz, 1 at 80 MHz (clock to LD1 pin is about 13.8 ns, more than the
    // 12.5 ns period; the LED pins are not timed)
    parameter integer PIN_LAG = 0;

    top_cmoda7 dut(.clk(clk), .btn0(btn0), .btn1(btn1), .ld1(ld1), .ld2(ld2),
                   .ld0_r(ld0_r), .ld0_g(ld0_g), .ld0_b(ld0_b), .uart_txd(txd));

    integer errors = 0, checks = 0, cycles, run1, bad;

    task chk;
        input [8*44:1] name;
        input [31:0]   got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %h expected %h", name, got, exp);
            end
        end
    endtask

    // press BTN1, count cycles until LD1; LD2 or an X on LD1 is an error
    task run_program;
        begin
            cycles = 0; bad = 0;
            btn1 = 1'b1;
            while (ld1 !== 1'b1 && cycles < 3000) begin
                @(negedge clk);
                cycles = cycles + 1;
                if (cycles == 100) btn1 = 1'b0;
                if (ld2 !== 1'b0 || (ld1 !== 1'b0 && ld1 !== 1'b1)) bad = bad + 1;
            end
            btn1 = 1'b0;
        end
    endtask

    //--------------------------------------------------------- UART receiver
    reg [7:0] rx_buf [0:4095];
    integer   rx_n = 0, rx_bad = 0, x_seen = 0, rb;
    reg [7:0] rx_sh;
    reg       armed = 1'b0;                        // X is counted after power-up only

    // inside a report, characters are 10 bits + 2 cycles apart, so the
    // spacing checks the bit period
    integer   cyc = 0, t_prev = -1000000, spacing_n = 0, spacing_bad = 0;
    reg       new_report;                          // the previous four were CR LF CR LF
    always @(negedge clk) cyc = cyc + 1;

    always begin
        @(negedge txd);
        if (txd === 1'b0) begin                    // a real start bit, not X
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

    always @(negedge clk)
        if (armed && txd !== 1'b0 && txd !== 1'b1) x_seen = x_seen + 1;

    //------------------------------------------------------- report decoding
    integer rp = 0;                                // read pointer into rx_buf

    task exp_char;
        input [8*44:1] what;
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

    task exp_str;
        input [8*44:1] what;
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

    task parse_hex;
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

    // One whole report: registers all zero, or the golden table
    task exp_report;
        input [8*8:1]  word;
        input integer  wlen;
        input          use_golden;
        input [15:0]   e_led;
        input [31:0]   e_pc;
        integer total, j, c;
        reg [31:0] r;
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
                chk("LED line", r, e_led);
                exp_eol;
                exp_str("PC prefix", "PC:  ", 5);
                parse_hex(8, r);
                chk("PC line", r, e_pc);
                exp_eol;
                for (j = 0; j < 32; j = j + 1) begin
                    exp_regname(j);
                    parse_hex(8, r);
                    checks = checks + 1;
                    if (r !== (use_golden ? golden(j) : 32'd0)) begin
                        errors = errors + 1;
                        $display("  FAIL R%0d line: %h expected %h", j, r, use_golden ? golden(j) : 32'd0);
                    end
                    exp_eol;
                end
                exp_eol;                           // the empty line
            end
        end
    endtask

    //------------------------------------------------------------------ run
    initial begin
        $display("=== tb_cmoda7_pins (pins only) ===");

        repeat (300) @(negedge clk);
        armed = 1'b1;
        chk("power-on: LD1 off",       ld1,   1'b0);
        chk("power-on: LD2 off",       ld2,   1'b0);
        chk("power-on: LD0 red off",   ld0_r, 1'b1);
        chk("power-on: LD0 blue off",  ld0_b, 1'b1);
        chk("power-on: LD0 green off", ld0_g, 1'b1);
        exp_report("READY", 5, 1'b0, 16'h0000, 32'd0);
        chk("power-on: still no LED",  {ld1, ld2}, 2'b00);

        run_program;
        run1 = cycles;
        $display("  run 1: LD1 on %0d cycles after BTN1", cycles);
        chk("run 1: LD1 on",           ld1, 1'b1);
        chk("run 1: LD2 off",          ld2, 1'b0);
        chk("run 1: no LD2, no X",     bad, 0);
        chk("run 1: same as RTL",      cycles, 1000 + PIN_LAG);
        exp_report("PASS", 4, 1'b1, GOLDEN_LED, GOLDEN_PC);

        repeat (500) @(negedge clk);
        chk("run 1: LD1 holds",        ld1, 1'b1);

        btn0 = 1'b1; repeat (20) @(negedge clk); btn0 = 1'b0;
        repeat (300) @(negedge clk);
        chk("reset: LD1 off",          ld1, 1'b0);
        chk("reset: LD2 off",          ld2, 1'b0);
        exp_report("READY", 5, 1'b1, 16'h0000, 32'd0);    // registers still dirty

        run_program;
        $display("  run 2: LD1 on %0d cycles after BTN1", cycles);
        chk("run 2: LD1 on",           ld1, 1'b1);
        chk("run 2: LD2 off",          ld2, 1'b0);
        chk("run 2: no LD2, no X",     bad, 0);
        chk("run 2: same cycles",      cycles, run1);
        exp_report("PASS", 4, 1'b1, GOLDEN_LED, GOLDEN_PC);

        chk("UART line never X",       x_seen, 0);
        chk("UART framing clean",      rx_bad, 0);
        chk("UART spacing measured",   (spacing_n > 2000), 1'b1);
        chk("UART bit period exact",   spacing_bad, 0);
        chk("UART idle high at end",   txd, 1'b1);

        $display("--- tb_cmoda7_pins: %0d checks, %0d failures, %0d characters ---",
                 checks, errors, rx_n);
        if (errors == 0) $display("*** tb_cmoda7_pins PASSED ***");
        else             $display("*** tb_cmoda7_pins FAILED ***");
        $finish;
    end

endmodule
