//==============================================================================
// tb_reg_dump.v  --  Testbench for reg_dump.v (when reports are sent)
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Drives reg_dump directly (UART at 8 clocks per bit) and records the STATUS
// of every report it starts.  Checks READY after reset, PASS / FAIL /
// TIMEOUT / RUNNING, button presses during a report and a report cut by
// reset.  The report text is checked in tb_uart_dump.
//==============================================================================

`timescale 1ns / 1ps

module tb_reg_dump;

    parameter [23:0] READY_DELAY = 24'd300;

    localparam [2:0] ST_READY = 3'd0, ST_PASS = 3'd1, ST_FAIL = 3'd2,
                     ST_TIMEOUT = 3'd3, ST_RUNNING = 3'd4;

    reg clk = 1'b0;
    always #41.665 clk = ~clk;                     // 12 MHz

    reg         reset = 1'b1, halted = 1'b0, pass = 1'b0, stuck = 1'b0, print_req = 1'b0;
    reg  [15:0] led = 16'h0000;
    reg  [31:0] pc  = 32'd0;
    wire [4:0]  rf_addr;
    wire [31:0] rf_data = {27'd0, rf_addr};
    wire        uart_start, uart_busy, txd;
    wire [7:0]  uart_data;

    reg_dump #(.READY_DELAY(READY_DELAY)) u(
        .clk(clk), .reset(reset), .halted(halted), .pass(pass), .stuck(stuck),
        .print_req(print_req), .led(led), .pc(pc), .rf_addr(rf_addr), .rf_data(rf_data),
        .uart_start(uart_start), .uart_data(uart_data), .uart_busy(uart_busy));

    uart_tx #(.CLKS_PER_BIT(8)) t(.clk(clk), .start(uart_start), .data(uart_data),
                                  .busy(uart_busy), .txd(txd));

    //----------------------------------------------- every report that starts
    reg [2:0] seq [0:63];
    integer   nrep = 0, bad_start = 0;
    reg [1:0] st_prev = 2'd0;
    always @(posedge clk) begin
        st_prev <= u.state;
        if (st_prev == 2'd0 && u.state == 2'd1) begin      // S_IDLE -> S_LOAD
            seq[nrep] = u.status;
            nrep = nrep + 1;
        end
        if (uart_start && uart_busy) bad_start = bad_start + 1;
    end

    //---------------------------------------------------------------- checks
    integer errors = 0, checks = 0, i, n;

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

    task pulse;                                    // one-cycle print_req
        begin @(negedge clk); print_req = 1'b1; @(negedge clk); print_req = 1'b0; end
    endtask

    task wait_quiet;                               // idle, nothing pending, 200 cycles
        begin
            n = 0;
            while (n < 200) begin
                @(negedge clk);
                if (u.state == 2'd0 && !u.ready_pending && !u.button_pending) n = n + 1;
                else n = 0;
            end
        end
    endtask

    task do_reset;                                 // like the wrapper: halted drops with reset
        begin
            reset = 1'b1; halted = 1'b0; stuck = 1'b0;
            wait_cyc(5);
            reset = 1'b0;
        end
    endtask

    //------------------------------------------------------------------ run
    initial begin
        $display("=== tb_reg_dump  (trigger logic, UART at 8 clocks per bit) ===");

        //------------------------------------- 1. power-up: READY after the delay
        wait_cyc(2);
        reset = 1'b0;
        wait_cyc(READY_DELAY - 50);
        chk("power-up: nothing before the delay",  nrep, 0);
        wait_cyc(100);
        chk("power-up: READY started after it",    nrep, 1);
        chk("power-up: it is READY",               seq[0], ST_READY);
        wait_quiet;
        chk("power-up: nothing more",              nrep, 1);

        //--------------------------------------- 2. flickering reset: one READY
        repeat (6) begin reset = ~reset; wait_cyc(40); end  // three pulses, ends low
        wait_cyc(READY_DELAY - 100);
        chk("flicker: nothing before the delay",   nrep, 1);
        wait_quiet;
        chk("flicker: exactly one READY",          nrep, 2);
        chk("flicker: it is READY",                seq[1], ST_READY);

        //---------------------------------- 3. halt: PASS once; a press: once more
        led = 16'h600D; pc = 32'd215; halted = 1'b1; pass = 1'b1;
        wait_quiet;
        chk("halt: one PASS report",               nrep, 3);
        chk("halt: it is PASS",                    seq[2], ST_PASS);
        pulse;
        wait_quiet;
        chk("press: PASS again",                   nrep, 4);
        chk("press: it is PASS",                   seq[3], ST_PASS);
        wait_quiet;
        chk("press: only once",                    nrep, 4);

        //--------------------------- 4. presses during a report and on the edge
        pulse;                                               // A: starts a report
        wait_cyc(100);
        pulse;                                               // B: remembered
        @(negedge clk);
        while (!(u.state == 2'd0 && u.button_pending)) @(negedge clk);
        print_req = 1'b1;                                    // C: the edge that consumes B
        @(negedge clk);
        print_req = 1'b0;
        wait_quiet;
        chk("A, B and C all reported",             nrep, 7);
        chk("A is PASS",                           seq[4], ST_PASS);
        chk("B is PASS",                           seq[5], ST_PASS);
        chk("C is PASS",                           seq[6], ST_PASS);

        //---------------------------- 5. stuck: TIMEOUT, RUNNING, FAIL at the halt
        do_reset;
        pass = 1'b0; led = 16'h0007; pc = 32'd40;
        wait_quiet;
        chk("reset: READY",                        nrep, 8);
        chk("reset: it is READY",                  seq[7], ST_READY);
        stuck = 1'b1;
        wait_quiet;
        chk("stuck: one TIMEOUT",                  nrep, 9);
        chk("stuck: it is TIMEOUT",                seq[8], ST_TIMEOUT);
        wait_quiet;
        chk("stuck: not repeated",                 nrep, 9);
        pulse;
        wait_quiet;
        chk("stuck press: RUNNING",                nrep, 10);
        chk("stuck press: it is RUNNING",          seq[9], ST_RUNNING);
        halted = 1'b1; stuck = 1'b0;                         // halts, LED != pass word
        wait_quiet;
        chk("late halt: one FAIL",                 nrep, 11);
        chk("late halt: it is FAIL",               seq[10], ST_FAIL);
        wait_quiet;
        chk("late halt: nothing more",             nrep, 11);

        //------------------------- 6. a halt during the READY report: PASS after
        do_reset;
        i = nrep;
        while (nrep == i) @(negedge clk);                    // READY has started
        wait_cyc(200);
        halted = 1'b1; pass = 1'b1; led = 16'h600D;
        wait_quiet;
        chk("halt during READY: two reports",      nrep, i + 2);
        chk("halt during READY: READY then PASS",  {seq[i], seq[i+1]}, {ST_READY, ST_PASS});

        //------------------------------------- 7. a report cut by reset: READY
        pulse;                                               // PASS starts
        wait_cyc(1000);
        chk("cut: a report is in progress",        (u.state != 2'd0), 1'b1);
        i = nrep;
        do_reset;
        chk("cut: back in idle",                   u.state, 2'd0);
        chk("cut: start line released",            uart_start, 1'b0);
        wait_quiet;
        chk("cut: READY and nothing else",         nrep, i + 1);
        chk("cut: it is READY",                    seq[i], ST_READY);

        //------------------------------------------------------------ 8. the UART
        chk("start never offered while busy",      bad_start, 0);

        $display("--- tb_reg_dump: %0d checks, %0d failures, %0d reports ---", checks, errors, nrep);
        if (errors == 0) $display("*** tb_reg_dump PASSED ***");
        else             $display("*** tb_reg_dump FAILED ***");
        $finish;
    end

endmodule
