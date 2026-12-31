//==============================================================================
// memory.v  --  Instruction + data memory with the LED register
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// 4096 x 32-bit words, word addressed, block RAM (a read takes one cycle).
// A write to word 0xFF0 also sets the LED register.  Reset clears only the
// LED register, not the RAM.  The program is loaded with $readmemb.
//==============================================================================

`timescale 1ns / 1ps

module memory #(
    parameter PROGRAM = "program.bin"
)(
    input             clk,
    input             reset,      // clears the LED register only
    input      [31:0] addr,
    input      [31:0] writedata,
    input             memwrite,
    output reg [31:0] readdata,
    output     [31:0] led_reg
);

    localparam LED_ADDR = 12'hFF0;

    reg [31:0] ram [0:4095];
    reg [31:0] led;

    wire [11:0] a = addr[11:0];

    integer i;
    initial begin
        for (i = 0; i < 4096; i = i + 1) ram[i] = 32'd0;
        led      = 32'd0;
        readdata = 32'd0;
        if (PROGRAM != "") $readmemb(PROGRAM, ram);
    end

    always @(posedge clk) begin
        if (memwrite) begin
            ram[a] <= writedata;
        end
        readdata <= ram[a];
    end

    // LED register at word 0xFF0 (the RAM word is written as well)
    always @(posedge clk) begin
        if (reset)                                led <= 32'd0;
        else if (memwrite && (a == LED_ADDR))     led <= writedata;
    end

    assign led_reg = led;

endmodule
