`timescale 1ns / 1ns
// Behavioural MCP3208 (Microchip DS21298, section 5 and figure 5-1).
// Reads DIN on rising edges, changes DOUT on falling edges. DOUT floats until
// the null bit, as on the real part. Also checks the main timing limits.
module mcp3208_model (
    input  wire        cs_n,
    input  wire        sclk,
    input  wire        din,
    output wire        dout,
    input  wire [95:0] analog            // eight 12-bit codes, channel 0 in the low bits
);
    integer    violations = 0;
    integer    n;                        // rising edges since the start bit, start = 1
    reg  [3:0] cfg;                      // single-ended, D2, D1, D0
    reg [11:0] code;
    reg        drive = 1'b0, bit_out = 1'b0;
    time       t_cs_rise = 0, t_cs_fall = 0, t_rise = 0;

    assign dout = drive ? bit_out : 1'bz;

    always @(negedge cs_n) begin
        if (t_cs_rise != 0 && $time - t_cs_rise < 500) begin
            violations = violations + 1; $display("  MCP3208: CS high for less than 500 ns");
        end
        t_cs_fall = $time; t_rise = 0; n = 0; drive = 1'b0;
    end

    always @(posedge cs_n) begin
        t_cs_rise = $time; drive = 1'b0;
    end

    always @(posedge sclk) if (!cs_n) begin
        if ($time - t_cs_fall < 100) begin
            violations = violations + 1; $display("  MCP3208: clock too soon after CS");
        end
        if (t_rise != 0 && $time - t_rise < 1000) begin
            violations = violations + 1; $display("  MCP3208: clock faster than 1 MHz");
        end
        t_rise = $time;
        if (n > 0 || din) n = n + 1;
        if (n >= 2 && n <= 5) cfg = {cfg[2:0], din};
        if (n == 5) code = analog[12 * cfg[2:0] +: 12];
    end

    always @(negedge sclk) if (!cs_n) begin
        if (n == 6) begin
            drive = 1'b1; bit_out = 1'b0;                     // null bit
            if (!cfg[3]) begin
                violations = violations + 1; $display("  MCP3208: not in single-ended mode");
            end
        end else if (n >= 7 && n <= 18) begin
            bit_out = code[18 - n];
        end
    end
endmodule
