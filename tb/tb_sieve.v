//==============================================================================
// tb_sieve.v  --  Runs sieve.mem on the whole CPU
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Runs the sieve program until HALT.  The bench works out the answer itself
// by trial division and checks the prime flags in memory, the 10 largest
// primes at 0x201..0x20A, the copy in R10..R19 and the LED.  Needs sieve.mem.
//==============================================================================

`timescale 1ns / 1ps

module tb_sieve;

    parameter PROG = "sieve.mem";

    reg clk = 1'b0, reset, step_en;
    wire [15:0] LED;

    integer errors = 0, checks = 0, cycles = 0;
    integer n, i, k, found, flag_err;
    reg [31:0] exp_out [0:9];

    localparam S_HALT = 4'd15;
    localparam MAXCYC = 2000000;
    localparam BASE   = 1024;          // array at 0x400
    localparam IN     = 512;           // N at 0x200
    localparam OUT    = 513;           // primes at 0x201..0x20A

    always #5 clk = ~clk;

    top #(.PROGRAM(PROG)) dut(.clk(clk), .reset(reset),
                              .step_en(step_en), .LED(LED));

    function is_prime;
        input integer x;
        integer d;
        begin
            is_prime = (x >= 2);
            for (d = 2; d * d <= x; d = d + 1)
                if (x % d == 0) is_prime = 1'b0;
        end
    endfunction

    task chk;
        input [8*30:1] name;
        input [31:0]   got, exp;
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1;
                $display("  FAIL %0s: %0d expected %0d", name, got, exp);
            end
        end
    endtask

    initial begin
        $display("=== tb_sieve  (%0s) ===", PROG);
        reset = 1'b1; step_en = 1'b1;
        repeat (2) @(negedge clk);
        reset = 1'b0;

        while (dut.state_dbg !== S_HALT && cycles < MAXCYC) begin
            @(negedge clk);
            cycles = cycles + 1;
        end
        $display("  halted after %0d cycles, LED = %h", cycles, LED);
        chk("reached HALT", {28'd0, dut.state_dbg}, {28'd0, S_HALT});

        n = dut.u_mem.ram[IN];
        $display("  N = %0d", n);

        // every flag in the array, 2 .. N-1
        flag_err = 0;
        for (i = 2; i < n; i = i + 1) begin
            checks = checks + 1;
            if (dut.u_mem.ram[BASE+i] !== {31'd0, is_prime(i)}) begin
                errors = errors + 1;
                if (flag_err < 5)
                    $display("  FAIL flag[%0d] = %0d, %0d is %0s", i,
                             dut.u_mem.ram[BASE+i], i,
                             is_prime(i) ? "prime" : "not prime");
                flag_err = flag_err + 1;
            end
        end
        if (flag_err == 0) $display("  all %0d flags correct", n - 2);

        // the 10 largest primes below N, small to large (0 if there are fewer)
        for (i = 0; i < 10; i = i + 1) exp_out[i] = 0;
        found = 0;
        for (k = n - 1; k >= 2 && found < 10; k = k - 1)
            if (is_prime(k)) begin
                exp_out[9 - found] = k;
                found = found + 1;
            end

        $write("  primes @0x201:");
        for (i = 0; i < 10; i = i + 1) $write(" %0d", dut.u_mem.ram[OUT+i]);
        $write("\n");
        for (i = 0; i < 10; i = i + 1) begin
            chk("prime in memory", dut.u_mem.ram[OUT+i],          exp_out[i]);
            chk("prime in R10..R19", dut.u_cpu.u_d.u_rf.rf[10+i], exp_out[i]);
        end
        chk("LED = largest prime", {16'd0, LED}, exp_out[9]);

        $display("--- tb_sieve: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_sieve PASSED ***");
        else             $display("*** tb_sieve FAILED ***");
        $finish;
    end

endmodule
