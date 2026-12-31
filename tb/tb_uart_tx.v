//==============================================================================
// tb_uart_tx.v  --  Testbench for uart_tx.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Two copies: 104 clocks per bit (the board) and 8 (used in tb_uart_dump).
// Sends bytes and checks the start bit, 8 data bits LSB first, the stop bit,
// the bit time and the busy signal.  A start pulse while busy is ignored.
// The line stays high between bytes and is never X.
//==============================================================================

`timescale 1ns / 1ps

module tb_uart_tx;

    reg clk = 1'b0;
    always #41.665 clk = ~clk;                     // 12 MHz

    reg        start1 = 1'b0, start2 = 1'b0;
    reg  [7:0] data1  = 8'h00, data2  = 8'h00;
    wire       busy1, txd1, busy2, txd2;

    uart_tx #(.CLKS_PER_BIT(104)) u1(.clk(clk), .start(start1), .data(data1),
                                     .busy(busy1), .txd(txd1));
    uart_tx #(.CLKS_PER_BIT(8))   u2(.clk(clk), .start(start2), .data(data2),
                                     .busy(busy2), .txd(txd2));

    integer errors = 0, checks = 0, x_seen = 0, lows = 0;
    reg     armed = 1'b0;                          // count X only after power-up
    always @(negedge clk)
        if (armed && ((txd1 !== 1'b0 && txd1 !== 1'b1) || (txd2 !== 1'b0 && txd2 !== 1'b1)))
            x_seen = x_seen + 1;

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

    // send byte b through copy inst (bit time c), read each bit in its middle;
    // poke = 1 also pulses start in the middle of the frame
    task frame;
        input integer inst;
        input integer c;
        input [7:0]   b;
        input         poke;
        integer k, cyc;
        reg [9:0] got;
        begin
            @(negedge clk);
            if (inst == 1) begin start1 = 1'b1; data1 = b; end
            else           begin start2 = 1'b1; data2 = b; end
            @(negedge clk);                       // accepted at the edge in between: cycle 0
            if (inst == 1) start1 = 1'b0; else start2 = 1'b0;
            cyc = 0;
            chk("busy from the accepting edge", (inst == 1) ? busy1 : busy2, 1'b1);
            for (k = 0; k < 10; k = k + 1) begin
                while (cyc < k * c + c / 2) begin @(negedge clk); cyc = cyc + 1; end
                got[k] = (inst == 1) ? txd1 : txd2;
                if (poke && k == 4) begin         // a start pulse mid-frame
                    if (inst == 1) begin start1 = 1'b1; data1 = ~b; end
                    else           begin start2 = 1'b1; data2 = ~b; end
                    @(negedge clk); cyc = cyc + 1;
                    if (inst == 1) start1 = 1'b0; else start2 = 1'b0;
                end
            end
            chk("start bit low",             got[0],   1'b0);
            chk("8 data bits, LSB first",    got[8:1], b);
            chk("stop bit high",             got[9],   1'b1);
            while (cyc < 10 * c - 1) begin @(negedge clk); cyc = cyc + 1; end
            chk("busy through the stop bit", (inst == 1) ? busy1 : busy2, 1'b1);
            @(negedge clk); cyc = cyc + 1;
            chk("busy clear after 10 bits",  (inst == 1) ? busy1 : busy2, 1'b0);
            chk("line idle high after",      (inst == 1) ? txd1 : txd2, 1'b1);
        end
    endtask

    initial begin
        $display("=== tb_uart_tx ===");
        repeat (5) @(negedge clk);
        armed = 1'b1;
        chk("idle high before the first byte (104)", txd1, 1'b1);
        chk("idle high before the first byte (8)",   txd2, 1'b1);
        chk("not busy at power-up",                  {busy1, busy2}, 2'b00);

        lows = 0;
        repeat (300) begin @(negedge clk); if (txd1 !== 1'b1) lows = lows + 1; end
        chk("no start: line stays high", lows, 0);

        frame(1, 104, 8'h55, 1'b0);
        frame(1, 104, 8'hAA, 1'b0);
        frame(1, 104, 8'h00, 1'b0);
        frame(1, 104, 8'hFF, 1'b0);
        frame(1, 104, 8'h41, 1'b1);              // "A", start pulsed mid-frame
        frame(1, 104, 8'h0D, 1'b0);              // CR, 2 cycles after the stop bit
        frame(1, 104, 8'h0A, 1'b0);

        frame(2, 8, 8'h5A, 1'b0);
        frame(2, 8, 8'hA5, 1'b1);
        frame(2, 8, 8'h00, 1'b0);
        frame(2, 8, 8'hFF, 1'b0);
        frame(2, 8, 8'h31, 1'b0);

        chk("line never X", x_seen, 0);

        $display("--- tb_uart_tx: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_uart_tx PASSED ***");
        else             $display("*** tb_uart_tx FAILED ***");
        $finish;
    end

endmodule
