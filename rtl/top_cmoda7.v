//==============================================================================
// top_cmoda7.v  --  Top level for the Digilent Cmod A7-35T board
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// 12 MHz clock.  BTN0 = reset.  BTN1 = start the program, then each press
// prints a UART report (BTN1 is ignored for GUARD_CYCLES after each edge).
// LD1 = pass, LD2 = fail, LD2 blinking = no halt after TIMEOUT_CYCLES,
// LD0 green blinking = board is alive.  The RGB LED is active low.
//==============================================================================

`timescale 1ns / 1ps

module top_cmoda7 #(
    parameter        PROGRAM        = "selftest.mem",
    parameter [15:0] PASS_WORD      = 16'h600D,
    parameter [23:0] TIMEOUT_CYCLES = 24'd12_000_000,   // 1 s at 12 MHz
    parameter        BEAT_BIT       = 22,               // alive: 0.70 s period
    parameter        STUCK_BIT      = 20,               // stuck: 0.17 s period
    parameter [23:0] GUARD_CYCLES   = 24'd1_200_000,    // BTN1 dead time: 100 ms
    parameter [23:0] READY_DELAY_CYCLES = 24'd240_000,  // READY 20 ms after reset
    parameter        UART_DIV       = 104               // 12 MHz / 104 = 115,385 baud
)(
    input  clk,
    input  btn0,
    input  btn1,
    output ld1,
    output ld2,
    output ld0_r,
    output ld0_g,
    output ld0_b,
    output uart_txd
);

    //------------------------------------------------------- input synchronisers
    (* ASYNC_REG = "TRUE" *) reg [1:0] rst_sync = 2'b11;
    (* ASYNC_REG = "TRUE" *) reg [1:0] run_sync = 2'b00;
    always @(posedge clk) begin
        rst_sync <= {rst_sync[0], btn0};
        run_sync <= {run_sync[0], btn1};
    end
    wire cpu_reset = rst_sync[1];

    //--------------------------------------------------------------- run flag
    reg run = 1'b0;
    always @(posedge clk) begin
        if (cpu_reset)        run <= 1'b0;
        else if (run_sync[1]) run <= 1'b1;
    end

    //------------------------------------------------- BTN1 again: print now
    // print_req: one-cycle pulse for a BTN1 press while the program runs,
    // after the guard time.  Every BTN1 edge restarts the guard.
    reg        run_prev  = 1'b0;
    reg [23:0] guard_cnt = 24'd0;
    reg        print_req = 1'b0;
    wire       btn1_rise = run_sync[1] & ~run_prev;
    wire       btn1_edge = run_sync[1] ^ run_prev;
    always @(posedge clk) begin
        run_prev <= run_sync[1];
        if (cpu_reset) begin
            guard_cnt <= 24'd0;
            print_req <= 1'b0;
        end
        else begin
            print_req <= btn1_rise & run & (guard_cnt == 24'd0);
            if (btn1_edge)               guard_cnt <= GUARD_CYCLES - 24'd1;
            else if (guard_cnt != 24'd0) guard_cnt <= guard_cnt - 24'd1;
        end
    end

    //----------------------------------------------------------------- the CPU
    wire [15:0] led_word;
    wire        halted;
    wire [31:0] pc, rf_data;
    wire [4:0]  rf_addr;

    top #(.PROGRAM(PROGRAM)) u_top(
        .clk     (clk),
        .reset   (cpu_reset),
        .step_en (run),
        .LED     (led_word),
        .halted  (halted),
        // monitor, read only, for the UART report
        .pc_dbg      (pc),
        .dbg_regaddr (rf_addr),
        .dbg_regdata (rf_data)
    );

    //----------------------------------------------------------- stuck detector
    reg [23:0] run_cnt   = 24'd0;
    reg        timed_out = 1'b0;
    always @(posedge clk) begin
        if (!run) begin
            run_cnt   <= 24'd0;
            timed_out <= 1'b0;
        end
        else if (run_cnt == TIMEOUT_CYCLES - 24'd1) timed_out <= 1'b1;
        else                                        run_cnt   <= run_cnt + 24'd1;
    end

    //--------------------------------------------------------------------- LEDs
    reg [23:0] beat = 24'd0;
    always @(posedge clk) beat <= beat + 24'd1;

    wire pass  = halted && (led_word == PASS_WORD);
    wire fail  = halted && (led_word != PASS_WORD);
    wire stuck = timed_out && !halted;

    assign ld1   = pass;
    assign ld2   = fail | (stuck & beat[STUCK_BIT]);

    assign ld0_g = ~(beat[BEAT_BIT] & (beat[2:0] == 3'd0));   // dim green blink
    assign ld0_r = 1'b1;                                       // off
    assign ld0_b = 1'b1;                                       // off

    //-------------------------------------------------------------- UART report
    wire       uart_start, uart_busy;
    wire [7:0] uart_data;

    reg_dump #(.READY_DELAY(READY_DELAY_CYCLES)) u_dump(
        .clk        (clk),
        .reset      (cpu_reset),
        .halted     (halted),
        .pass       (pass),
        .stuck      (stuck),
        .print_req  (print_req),
        .led        (led_word),
        .pc         (pc),
        .rf_addr    (rf_addr),
        .rf_data    (rf_data),
        .uart_start (uart_start),
        .uart_data  (uart_data),
        .uart_busy  (uart_busy)
    );

    uart_tx #(.CLKS_PER_BIT(UART_DIV)) u_uart(
        .clk   (clk),
        .start (uart_start),
        .data  (uart_data),
        .busy  (uart_busy),
        .txd   (uart_txd)
    );

endmodule
