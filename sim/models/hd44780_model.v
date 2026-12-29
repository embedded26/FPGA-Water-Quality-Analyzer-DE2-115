`timescale 1ns / 1ns
// Behavioural 16x2 HD44780 display in 8-bit mode. Keeps the visible text and
// checks start-up, execution and enable-pulse times.
module hd44780_model (
    input  wire       en,
    input  wire       rs,
    input  wire       rw,
    input  wire [7:0] data
);
    integer    violations = 0;
    integer    writes = 0;
    integer    k;
    reg [7:0]  ram [0:127];
    reg [6:0]  addr = 7'd0;
    reg        display_on = 1'b0;
    time       t_rise = 0, busy_until = 15_000_000, t_setup = 0;

    initial for (k = 0; k < 128; k = k + 1) ram[k] = "?";

    function [127:0] line(input [6:0] first);
        integer c;
        for (c = 0; c < 16; c = c + 1) line[8 * (15 - c) +: 8] = ram[first + c];
    endfunction

    task bad(input [8*40-1:0] why);
        begin violations = violations + 1; $display("  LCD at %0t: %0s", $time, why); end
    endtask

    always @(rs or data) begin
        t_setup = $time;
        if (en) bad("bus changed while E was high");
    end

    always @(posedge en) begin
        t_rise = $time;
        if ($time - t_setup < 60) bad("bus set-up time below 60 ns");
        if ($time < busy_until)   bad("written while busy");
        if (rw)                   bad("read cycle not expected");
    end

    always @(negedge en) if (t_rise != 0) begin
        if ($time - t_rise < 450) bad("enable pulse below 450 ns");
        writes = writes + 1;
        busy_until = $time + 37_000;
        if (rs) begin
            ram[addr] = data;
            addr = addr + 7'd1;
        end else casez (data)
            8'b1???????: addr = data[6:0];
            8'b01??????: bad("character RAM not expected");
            8'b001?????: begin
                if (data[4:3] != 2'b11) bad("not 8-bit, two-line mode");
                if (writes == 1) busy_until = $time + 4_100_000;
                if (writes == 2) busy_until = $time + 100_000;
            end
            8'b0001????: bad("shift not expected");
            8'b00001???: display_on = data[2];
            8'b000001??: if (data[1:0] != 2'b10) bad("wrong entry mode");
            8'b0000001?: addr = 7'd0;
            8'b00000001: begin
                for (k = 0; k < 128; k = k + 1) ram[k] = " ";
                addr = 7'd0;
                busy_until = $time + 1_520_000;
            end
            default: bad("unknown command");
        endcase
    end
endmodule
