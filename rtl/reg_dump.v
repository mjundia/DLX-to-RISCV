//==============================================================================
// reg_dump.v  --  Prints the CPU state over the UART
// RISC-V Educational CPU (multi-cycle), TAU 0512.4400
//
// Sends STATUS, LED, PC and R0..R31 as text, one per line (same format as
// tb_dump.v).  A report goes out after reset (READY), when the CPU halts
// (PASS / FAIL), on timeout (TIMEOUT) and when BTN1 is pressed (print_req).
// Each value is copied into `holder` before its line is sent.
//==============================================================================

`timescale 1ns / 1ps

module reg_dump #(
    parameter [23:0] READY_DELAY = 24'd240_000     // quiet after reset before READY: 20 ms
)(
    input             clk,
    input             reset,
    // what happened
    input             halted,
    input             pass,          // halted with the pass word on the LEDs
    input             stuck,         // timed out and still running
    input             print_req,     // one-cycle pulse: print now
    // what to print
    input      [15:0] led,
    input      [31:0] pc,
    output     [4:0]  rf_addr,
    input      [31:0] rf_data,
    // characters out
    output reg        uart_start = 1'b0,
    output reg [7:0]  uart_data  = 8'h00,
    input             uart_busy
);

    //--------------------------------------------------------------- encodings
    localparam [2:0] ST_READY   = 3'd0, ST_PASS = 3'd1, ST_FAIL = 3'd2,
                     ST_TIMEOUT = 3'd3, ST_RUNNING = 3'd4;

    localparam [5:0] L_STATUS = 6'd0, L_LED = 6'd1, L_PC = 6'd2,
                     L_R0 = 6'd3, L_BLANK = 6'd35;        // R0..R31 = 3..34

    localparam [1:0] P_PREFIX = 2'd0, P_VALUE = 2'd1, P_EOL = 2'd2;

    localparam [1:0] S_IDLE = 2'd0, S_LOAD = 2'd1, S_SEND = 2'd2, S_GAP = 2'd3;

    //------------------------------------------------------------- functions
    function [3:0] word_len;
        input [2:0] s;
        case (s)
            ST_READY:   word_len = 4'd5;
            ST_PASS:    word_len = 4'd4;
            ST_FAIL:    word_len = 4'd4;
            ST_TIMEOUT: word_len = 4'd7;
            default:    word_len = 4'd7;                   // RUNNING
        endcase
    endfunction

    function [7:0] word_char;
        input [2:0] s;
        input [3:0] i;
        case (s)
            ST_READY:   case (i)
                            4'd0: word_char = "R"; 4'd1: word_char = "E";
                            4'd2: word_char = "A"; 4'd3: word_char = "D";
                            default: word_char = "Y";
                        endcase
            ST_PASS:    case (i)
                            4'd0: word_char = "P"; 4'd1: word_char = "A";
                            default: word_char = "S";
                        endcase
            ST_FAIL:    case (i)
                            4'd0: word_char = "F"; 4'd1: word_char = "A";
                            4'd2: word_char = "I"; default: word_char = "L";
                        endcase
            ST_TIMEOUT: case (i)
                            4'd0: word_char = "T"; 4'd1: word_char = "I";
                            4'd2: word_char = "M"; 4'd3: word_char = "E";
                            4'd4: word_char = "O"; 4'd5: word_char = "U";
                            default: word_char = "T";
                        endcase
            default:    case (i)                           // RUNNING
                            4'd0: word_char = "R"; 4'd1: word_char = "U";
                            4'd2: word_char = "N"; 4'd3: word_char = "N";
                            4'd4: word_char = "I"; 4'd5: word_char = "N";
                            default: word_char = "G";
                        endcase
        endcase
    endfunction

    function [7:0] hex_char;                               // lower case, as %h
        input [3:0] n;
        hex_char = (n < 4'd10) ? (8'h30 + n) : (8'h61 + n - 4'd10);
    endfunction

    //------------------------------------------------------------------ state
    reg [1:0]  state  = S_IDLE;
    reg [5:0]  line   = L_STATUS;
    reg [1:0]  phase  = P_PREFIX;
    reg [3:0]  ci     = 4'd0;             // character index within the phase
    reg [31:0] holder = 32'd0;
    reg [2:0]  status = ST_READY;
    reg        line_done   = 1'b0;
    reg        report_done = 1'b0;

    reg        ready_pending    = 1'b1;   // READY after power-up, reset or not
    reg        halt_reported    = 1'b0;
    reg        timeout_reported = 1'b0;
    reg        button_pending   = 1'b0;
    reg [23:0] settle           = 24'd0;  // quiet cycles still needed before READY

    //------------------------------------------------------- line geometry
    wire [5:0] regn = line - L_R0;        // register number on the R lines
    assign rf_addr = regn[4:0];

    // decimal digits of the register number, 0 .. 31
    wire [1:0] tens = (regn[4:0] >= 5'd30) ? 2'd3 :
                      (regn[4:0] >= 5'd20) ? 2'd2 :
                      (regn[4:0] >= 5'd10) ? 2'd1 : 2'd0;
    wire [4:0] ones = regn[4:0] - ((tens == 2'd3) ? 5'd30 :
                                   (tens == 2'd2) ? 5'd20 :
                                   (tens == 2'd1) ? 5'd10 : 5'd0);

    reg [3:0] prefix_len, value_len;
    always @(*) begin
        case (line)
            L_STATUS: begin prefix_len = 4'd8; value_len = word_len(status); end
            L_LED:    begin prefix_len = 4'd5; value_len = 4'd4; end
            L_BLANK:  begin prefix_len = 4'd0; value_len = 4'd0; end
            default:  begin prefix_len = 4'd5; value_len = 4'd8; end   // PC, R0..R31
        endcase
    end

    wire [31:0] line_value = (line == L_LED) ? {led, 16'h0000} :
                             (line == L_PC)  ? pc : rf_data;

    //--------------------------------------------------------- the character
    reg [7:0] prefix_char;
    always @(*) begin
        prefix_char = " ";
        case (line)
            L_STATUS: case (ci)
                          4'd0: prefix_char = "S"; 4'd1: prefix_char = "T";
                          4'd2: prefix_char = "A"; 4'd3: prefix_char = "T";
                          4'd4: prefix_char = "U"; 4'd5: prefix_char = "S";
                          4'd6: prefix_char = ":"; default: prefix_char = " ";
                      endcase
            L_LED:    case (ci)
                          4'd0: prefix_char = "L"; 4'd1: prefix_char = "E";
                          4'd2: prefix_char = "D"; 4'd3: prefix_char = ":";
                          default: prefix_char = " ";
                      endcase
            L_PC:     case (ci)
                          4'd0: prefix_char = "P"; 4'd1: prefix_char = "C";
                          4'd2: prefix_char = ":"; default: prefix_char = " ";
                      endcase
            default:                                       // "R5:  " / "R10: "
                if (tens == 2'd0)
                    case (ci)
                        4'd0: prefix_char = "R"; 4'd1: prefix_char = 8'h30 + ones;
                        4'd2: prefix_char = ":"; default: prefix_char = " ";
                    endcase
                else
                    case (ci)
                        4'd0: prefix_char = "R"; 4'd1: prefix_char = 8'h30 + tens;
                        4'd2: prefix_char = 8'h30 + ones; 4'd3: prefix_char = ":";
                        default: prefix_char = " ";
                    endcase
        endcase
    end

    reg [7:0] cur_char;
    always @(*) begin
        case (phase)
            P_PREFIX: cur_char = prefix_char;
            P_VALUE:  cur_char = (line == L_STATUS) ? word_char(status, ci)
                                                    : hex_char(holder[31:28]);
            default:  cur_char = (ci == 4'd0) ? 8'h0D : 8'h0A;   // CR, LF
        endcase
    end

    //-------------------------------------------------------------- sequencer
    always @(posedge clk) begin
        if (reset) begin
            state            <= S_IDLE;
            uart_start       <= 1'b0;
            ready_pending    <= 1'b1;
            halt_reported    <= 1'b0;
            timeout_reported <= 1'b0;
            button_pending   <= 1'b0;
            settle           <= READY_DELAY;
        end
        else begin
            if (print_req) button_pending <= 1'b1;
            if (settle != 24'd0) settle <= settle - 24'd1;

            case (state)
                S_IDLE: begin                         // choose the next report
                    uart_start <= 1'b0;
                    line       <= L_STATUS;
                    if (ready_pending) begin
                        if (settle == 24'd0) begin
                            status        <= ST_READY;
                            ready_pending <= 1'b0;
                            state         <= S_LOAD;
                        end
                    end
                    else if (halted && !halt_reported) begin
                        status        <= pass ? ST_PASS : ST_FAIL;
                        halt_reported <= 1'b1;
                        state         <= S_LOAD;
                    end
                    else if (stuck && !timeout_reported) begin
                        status           <= ST_TIMEOUT;
                        timeout_reported <= 1'b1;
                        state            <= S_LOAD;
                    end
                    else if (button_pending) begin
                        status         <= !halted ? ST_RUNNING :
                                          pass    ? ST_PASS : ST_FAIL;
                        button_pending <= print_req;  // a press on this edge stays
                        state          <= S_LOAD;
                    end
                end

                S_LOAD: begin                         // copy this line's value
                    holder      <= line_value;
                    ci          <= 4'd0;
                    phase       <= (prefix_len != 4'd0) ? P_PREFIX :
                                   (value_len  != 4'd0) ? P_VALUE  : P_EOL;
                    line_done   <= 1'b0;
                    report_done <= 1'b0;
                    state       <= S_SEND;
                end

                S_SEND: begin                         // one character to the UART
                    if (!uart_busy) begin
                        uart_start <= 1'b1;
                        uart_data  <= cur_char;
                        state      <= S_GAP;
                        case (phase)
                            P_PREFIX:
                                if (ci == prefix_len - 4'd1) begin
                                    ci    <= 4'd0;
                                    phase <= (value_len != 4'd0) ? P_VALUE : P_EOL;
                                end
                                else ci <= ci + 4'd1;
                            P_VALUE: begin
                                holder <= {holder[27:0], 4'h0};
                                if (ci == value_len - 4'd1) begin
                                    ci    <= 4'd0;
                                    phase <= P_EOL;
                                end
                                else ci <= ci + 4'd1;
                            end
                            default:                  // P_EOL: CR, then LF
                                if (ci == 4'd0) ci <= 4'd1;
                                else begin
                                    line_done <= 1'b1;
                                    if (line == L_BLANK) report_done <= 1'b1;
                                    else                 line        <= line + 6'd1;
                                end
                        endcase
                    end
                end

                default: begin                        // S_GAP: lets busy show
                    uart_start <= 1'b0;
                    state      <= !line_done   ? S_SEND :
                                  !report_done ? S_LOAD : S_IDLE;
                end
            endcase
        end
    end

endmodule
