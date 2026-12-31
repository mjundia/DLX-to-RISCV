//==============================================================================
// tb_selftest.v  --  Runs selftest.mem on the whole CPU
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Runs the self-test program until HALT and checks that it wrote 0x600D
// to the LEDs.  If not, the LED shows the number of the failing test.
// Needs selftest.mem (made by run_all.ps1).
//==============================================================================

`timescale 1ns / 1ps

module tb_selftest;

    parameter PROG = "selftest.mem";

    reg clk = 1'b0, reset, step_en;
    wire [15:0] LED;

    integer errors = 0, checks = 0, cycles = 0;

    localparam S_HALT = 4'd15;
    localparam MAXCYC = 20000;

    always #5 clk = ~clk;

    top #(.PROGRAM(PROG)) dut(.clk(clk), .reset(reset),
                              .step_en(step_en), .LED(LED));

    task chk;
        input [8*30:1] name;
        input [31:0]   got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %h expected %h", name, got, exp);
            end
        end
    endtask

    initial begin
        $display("=== tb_selftest  (on-CPU self-test, %0s) ===", PROG);
        reset = 1'b1; step_en = 1'b1;
        repeat (2) @(negedge clk);
        reset = 1'b0;

        while (dut.state_dbg !== S_HALT && cycles < MAXCYC) begin
            @(negedge clk);
            cycles = cycles + 1;
        end
        $display("  halted after %0d cycles, LED = %h", cycles, LED);

        chk("reached HALT", {28'd0, dut.state_dbg}, {28'd0, S_HALT});
        if (LED !== 16'h600D)
            $display("  ON-CPU SELF-TEST REPORTS FAILING TEST #%0d (see tests/selftest.asm)",
                     dut.u_mem.ram[511]);
        chk("LED verdict 0x600D", {16'd0, LED}, 32'h0000600D);
        chk("status word 0x1FF",  dut.u_mem.ram[511], 32'h0000600D);
        chk("fail marker 0x1FE clean", dut.u_mem.ram[510], 32'd0);

        $display("--- tb_selftest: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_selftest PASSED ***");
        else             $display("*** tb_selftest FAILED ***");
        $finish;
    end

endmodule
