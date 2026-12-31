//==============================================================================
// uart_tx.v  --  UART transmitter (8 data bits, no parity, 1 stop bit)
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Sends one byte per start pulse, LSB first.  Each bit lasts CLKS_PER_BIT
// clocks (104 at 12 MHz = 115200 baud).  busy is 1 while a byte is sent.
// No reset, so a CPU reset does not cut a byte in half.
//==============================================================================

`timescale 1ns / 1ps

module uart_tx #(
    parameter CLKS_PER_BIT = 104
)(
    input            clk,
    input            start,
    input      [7:0] data,
    output           busy,
    output reg       txd = 1'b1
);

    reg        sending = 1'b0;
    reg [8:0]  shift   = 9'h1FF;        // the data bits, then the stop bit
    reg [3:0]  nbits   = 4'd0;          // bits still to send after this one
    reg [15:0] cnt     = 16'd0;         // cycles left in the current bit

    always @(posedge clk) begin
        if (!sending) begin
            txd <= 1'b1;
            if (start) begin
                sending <= 1'b1;
                txd     <= 1'b0;                      // start bit
                shift   <= {1'b1, data};              // stop bit goes out last
                nbits   <= 4'd9;
                cnt     <= CLKS_PER_BIT - 1;
            end
        end
        else if (cnt != 16'd0) begin
            cnt <= cnt - 16'd1;
        end
        else if (nbits == 4'd0) begin                 // the stop bit is complete
            sending <= 1'b0;
        end
        else begin                                    // next bit
            txd   <= shift[0];
            shift <= {1'b1, shift[8:1]};
            nbits <= nbits - 4'd1;
            cnt   <= CLKS_PER_BIT - 1;
        end
    end

    assign busy = sending;

endmodule
