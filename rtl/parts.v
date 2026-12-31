//==============================================================================
// parts.v  --  Registers and muxes used by the datapath
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
//   flopr    register with reset                A, WriteData, ALUOut
//   flopenr  register with reset and enable     PC, OldPC, IR
//   mux2, mux3, mux4
// Reset is synchronous, active high.
//==============================================================================

`timescale 1ns / 1ps

//------------------------------------------------------------------ flopr
module flopr #(parameter WIDTH = 32)
   (input                  clk,
    input                  reset,
    input      [WIDTH-1:0] d,
    output reg [WIDTH-1:0] q);

    always @(posedge clk) begin
        if (reset) q <= {WIDTH{1'b0}};
        else       q <= d;
    end
endmodule

//---------------------------------------------------------------- flopenr
module flopenr #(parameter WIDTH = 32)
   (input                  clk,
    input                  reset,
    input                  en,
    input      [WIDTH-1:0] d,
    output reg [WIDTH-1:0] q);

    always @(posedge clk) begin
        if (reset)   q <= {WIDTH{1'b0}};
        else if (en) q <= d;
    end
endmodule

//------------------------------------------------------------------- mux2
module mux2 #(parameter WIDTH = 32)
   (input      [WIDTH-1:0] d0, d1,
    input                  s,
    output     [WIDTH-1:0] y);

    assign y = s ? d1 : d0;
endmodule

//------------------------------------------------------------------- mux3
module mux3 #(parameter WIDTH = 32)
   (input      [WIDTH-1:0] d0, d1, d2,
    input      [1:0]       s,
    output     [WIDTH-1:0] y);

    assign y = (s == 2'b00) ? d0 :
               (s == 2'b01) ? d1 :
               (s == 2'b10) ? d2 : {WIDTH{1'b0}};
endmodule

//------------------------------------------------------------------- mux4
module mux4 #(parameter WIDTH = 32)
   (input      [WIDTH-1:0] d0, d1, d2, d3,
    input      [1:0]       s,
    output     [WIDTH-1:0] y);

    assign y = (s == 2'b00) ? d0 :
               (s == 2'b01) ? d1 :
               (s == 2'b10) ? d2 : d3;
endmodule
