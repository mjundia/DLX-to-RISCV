//==============================================================================
// regfile.v  --  Register file, 32 x 32 bits
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Two read ports for the CPU (rs1, rs2), one write port, and a third read
// port (ad / rdd) used only by the UART report.  Reads are combinational,
// writes happen on the clock edge.  R0 always reads 0.
//==============================================================================

`timescale 1ns / 1ps

module regfile(
    input         clk,
    input         we3,
    input  [4:0]  a1,
    input  [4:0]  a2,
    input  [4:0]  a3,
    input  [4:0]  ad,
    input  [31:0] wd3,
    output [31:0] rd1,
    output [31:0] rd2,
    output [31:0] rdd
);

    reg [31:0] rf [0:31];

    // all registers start at 0 (there is no reset)
    integer i;
    initial begin
        for (i = 0; i < 32; i = i + 1) rf[i] = 32'd0;
    end

    always @(posedge clk) begin
        if (we3 && (a3 != 5'd0))
            rf[a3] <= wd3;
    end

    assign rd1 = (a1 == 5'd0) ? 32'd0 : rf[a1];
    assign rd2 = (a2 == 5'd0) ? 32'd0 : rf[a2];
    assign rdd = (ad == 5'd0) ? 32'd0 : rf[ad];

endmodule
