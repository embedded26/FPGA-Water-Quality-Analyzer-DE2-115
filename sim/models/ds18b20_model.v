`timescale 1ns / 1ns
// Behavioural DS18B20 with its own supply, alone on the bus.
// The output is the "pull low" control of an open-drain pin.
module ds18b20_model #(
    parameter T_CONV_NS = 750_000_000
) (
    input  wire        bus,
    output wire        pull_low,
    input  wire [15:0] temperature,
    input  wire        connected,
    input  wire        corrupt           // flip one bit of the scratchpad
);
    integer    violations = 0;
    integer    conversions = 0;
    integer    i, idx;
    reg        pulling = 1'b0;
    reg [15:0] result = 16'h0550;        // value after power-up: 85 C
    reg [7:0]  cmd;
    reg [71:0] pad;
    reg        ready = 1'b0;             // a presence pulse has been sent
    reg        sending = 1'b0, skipped = 1'b0;
    integer    nbits = 0;
    time       t_fall = 0, t_rise = 0, t_conv = 0;

    assign pull_low = pulling && connected;

    function [7:0] crc8(input [63:0] data, input integer nbytes);
        integer k;
        reg [7:0] c;
        begin
            c = 8'h00;
            for (k = 0; k < 8 * nbytes; k = k + 1)
                c = (c[0] ^ data[k]) ? ((c >> 1) ^ 8'h8C) : (c >> 1);
            crc8 = c;
        end
    endfunction

    task handle_command;
        if (!skipped) begin
            if (cmd == 8'hCC) skipped = 1'b1;
            else begin violations = violations + 1; $display("  DS18B20: unexpected ROM command %h", cmd); end
        end else if (cmd == 8'h44) begin
            t_conv = $time;
            conversions = conversions + 1;
        end else if (cmd == 8'hBE) begin
            if (t_conv != 0 && $time - t_conv >= T_CONV_NS) result = temperature;
            else begin violations = violations + 1; $display("  DS18B20: read before the conversion ended"); end
            pad = {8'h00, 8'h10, 8'h0C, 8'hFF, 8'h7F, 8'h46, 8'h4B, result};
            pad[71:64] = crc8(pad[63:0], 8);
            if (corrupt) pad[3] = ~pad[3];
            sending = 1'b1;
            idx = 0;
        end else begin
            violations = violations + 1; $display("  DS18B20: unexpected command %h", cmd);
        end
    endtask

    always @(negedge bus) if (!pulling) begin
        if (ready && t_rise != 0 && $time - t_rise < 1000) begin
            violations = violations + 1; $display("  DS18B20: recovery time below 1 us");
        end
        t_fall = $time;
        if (ready && sending) begin
            if (idx < 72 && !pad[idx]) begin
                pulling = 1'b1;
                #30_000 pulling = 1'b0;                       // must be valid for 15 us
            end
            idx = idx + 1;
        end else if (ready) begin
            // The sensor samples 15 to 60 us after the falling edge. Check that the
            // level is the same at both ends of that window.
            #15_000 cmd = {bus, cmd[7:1]};
            #44_000 if (bus !== cmd[7]) begin
                // Still low after a "1" sample cannot happen, low for longer is a reset.
                violations = violations + 1; $display("  DS18B20: bit not stable in the sample window");
            end
            nbits = nbits + 1;
            if (nbits == 8) begin nbits = 0; handle_command; end
        end
    end

    always @(posedge bus) begin
        t_rise = $time;
        if (!pulling && $time - t_fall >= 480_000) begin
            ready = 1'b0; sending = 1'b0; skipped = 1'b0; nbits = 0;
            #30_000 pulling = 1'b1;
            #120_000 pulling = 1'b0;
            #1 ready = 1'b1;
        end
    end
endmodule
