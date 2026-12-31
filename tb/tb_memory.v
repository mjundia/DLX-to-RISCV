//==============================================================================
// tb_memory.v  --  Testbench for memory.v
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Needs selftest.mem.  Checks program load, synchronous read and write,
// read during write (old word), only addr[11:0] used, and the LED
// register at word 0xFF0 (reset clears it, the RAM word stays).
//==============================================================================

`timescale 1ns / 1ps

module tb_memory;

    reg         clk = 1'b0, reset;
    reg  [31:0] addr, writedata;
    reg         memwrite;
    wire [31:0] readdata, led_reg;

    integer errors = 0, checks = 0;

    always #5 clk = ~clk;

    memory #(.PROGRAM("selftest.mem")) dut(
        .clk(clk), .reset(reset), .addr(addr), .writedata(writedata),
        .memwrite(memwrite), .readdata(readdata), .led_reg(led_reg));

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

    task step; begin @(negedge clk); end endtask

    initial begin
        $display("=== tb_memory ===");
        reset = 1'b1; memwrite = 1'b0; addr = 32'd0; writedata = 32'd0;
        step; reset = 1'b0;
        chk("LED cleared by reset", led_reg, 32'd0);

        //---- program load: word 0 = addi x30,x0,255 (first line of selftest)
        addr = 32'd0; step;
        chk("readmemb word 0", readdata, 32'b00001111111100000000111100010011);

        //---- write, then read back
        addr = 32'd100; writedata = 32'hCAFEBABE; memwrite = 1'b1; step;
        memwrite = 1'b0; addr = 32'd100; step;
        chk("write/readback", readdata, 32'hCAFEBABE);

        //---- read during write gives the old word
        addr = 32'd100; writedata = 32'h0DDBA11; memwrite = 1'b1; step;
        memwrite = 1'b0;
        chk("read-first old word", readdata, 32'hCAFEBABE);
        addr = 32'd100; step;
        chk("new word next cycle", readdata, 32'h0DDBA11);

        //---- only addr[11:0] is used
        addr = 32'h00000200; writedata = 32'h11112222; memwrite = 1'b1; step;
        memwrite = 1'b0;
        addr = 32'hABC00200; step;                    // same low 12 bits
        chk("addr[11:0] aliasing", readdata, 32'h11112222);

        //---- LED register at word 0xFF0
        addr = 32'hFF0; writedata = 32'h00BEEF50; memwrite = 1'b1; step;
        memwrite = 1'b0;
        chk("LED updated", led_reg, 32'h00BEEF50);
        addr = 32'hFF0; step;
        chk("0xFF0 reads back", readdata, 32'h00BEEF50);

        //---- LED holds on writes elsewhere
        addr = 32'd7; writedata = 32'h12345678; memwrite = 1'b1; step;
        memwrite = 1'b0;
        chk("LED holds", led_reg, 32'h00BEEF50);

        //---- reset clears the LED, the RAM word stays
        reset = 1'b1; step; reset = 1'b0;
        chk("LED cleared again", led_reg, 32'd0);
        addr = 32'hFF0; step;
        chk("RAM 0xFF0 survives reset", readdata, 32'h00BEEF50);

        $display("--- tb_memory: %0d checks, %0d failures ---", checks, errors);
        if (errors == 0) $display("*** tb_memory PASSED ***");
        else             $display("*** tb_memory FAILED ***");
        $finish;
    end

endmodule
