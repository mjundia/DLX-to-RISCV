//==============================================================================
// tb_dump.v  --  Dumps registers and memory after a run
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Runs dump_prog.mem until HALT and writes rtl_regout.txt, rtl_memout.txt
// and rtl_stats.txt in the same format as the C simulator, so the two can
// be compared (used by run_sim_tests.ps1).
//==============================================================================

`timescale 1ns / 1ps

module tb_dump;

    parameter PROG   = "dump_prog.mem";
    parameter MAXCYC = 1000000;

    reg clk = 1'b0, reset, step_en;
    wire [15:0] LED;

    integer cycles = 0, i, last, f;

    localparam S_HALT = 4'd15;

    always #5 clk = ~clk;

    top #(.PROGRAM(PROG)) dut(.clk(clk), .reset(reset),
                              .step_en(step_en), .LED(LED));

    initial begin
        reset = 1'b1; step_en = 1'b1;
        repeat (2) @(negedge clk);
        reset = 1'b0;

        while (dut.state_dbg !== S_HALT && cycles < MAXCYC) begin
            @(negedge clk);
            cycles = cycles + 1;
        end

        // ---- registers, same format as the simulator ----
        f = $fopen("rtl_regout.txt", "w");
        for (i = 0; i < 32; i = i + 1) begin
            if (i < 10) $fwrite(f, "R%0d:  %h\n", i, dut.u_cpu.u_d.u_rf.rf[i]);
            else        $fwrite(f, "R%0d: %h\n",  i, dut.u_cpu.u_d.u_rf.rf[i]);
        end
        $fclose(f);

        // ---- memory up to the last non-zero word ----
        last = 0;
        for (i = 4095; i >= 0; i = i - 1)
            if (last == 0 && dut.u_mem.ram[i] !== 32'd0) last = i;
        f = $fopen("rtl_memout.txt", "w");
        for (i = 0; i <= last; i = i + 1)
            $fwrite(f, "%h\n", dut.u_mem.ram[i]);
        $fclose(f);

        // ---- stats ----
        f = $fopen("rtl_stats.txt", "w");
        $fwrite(f, "cycles=%0d led=%h pc=%0d halted=%0d\n",
                cycles, dut.u_mem.led_reg, dut.u_cpu.pc_dbg,
                (dut.state_dbg === S_HALT) ? 1 : 0);
        $fclose(f);

        $display("tb_dump: %0s halted=%0d after %0d cycles, LED=%h, PC=%0d",
                 PROG, (dut.state_dbg === S_HALT) ? 1 : 0, cycles,
                 dut.u_mem.led_reg[15:0], dut.u_cpu.pc_dbg);
        $finish;
    end

endmodule
