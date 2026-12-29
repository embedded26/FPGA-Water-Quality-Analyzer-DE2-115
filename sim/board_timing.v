`timescale 1ns / 1ns
// The configuration that goes on the board: 50 MHz, the real averaging and the real waiting times,
// 2.6 seconds of it. The other testbenches shorten the waits. Runs in Verilator (make test-timing).
module board_timing;
    `include "check.vh"
    reg clk = 0, key_n = 0;
    reg [11:0] ph_code = 2069;                                // 2.5 V, pH 7.00
    wire cs_n, sclk, din, dout, lcd_rs, lcd_rw, lcd_en, lcd_on, lcd_blon, safe, unsafe;
    wire [7:0] lcd_data;
    wire [2:0] alarm, fault;
    wire [6:0] h0, h1, h2, h3, h4, h5, h6, h7;
    tri1 dq;
    wire dev_low;

    always #10 clk = ~clk;                                    // 50 MHz

    de2_115_top dut (
        .CLOCK_50(clk), .KEY0_N(key_n), .ADC_CS_N(cs_n), .ADC_SCLK(sclk), .ADC_DIN(din), .ADC_DOUT(dout),
        .OW_DQ(dq), .HEX0(h0), .HEX1(h1), .HEX2(h2), .HEX3(h3), .HEX4(h4), .HEX5(h5), .HEX6(h6), .HEX7(h7),
        .LCD_DATA(lcd_data), .LCD_RS(lcd_rs), .LCD_RW(lcd_rw), .LCD_EN(lcd_en), .LCD_ON(lcd_on),
        .LCD_BLON(lcd_blon), .LEDG_SAFE(safe), .LEDR_UNSAFE(unsafe), .LEDR_ALARM(alarm), .LEDR_FAULT(fault));

    mcp3208_model adc (.cs_n(cs_n), .sclk(sclk), .din(din), .dout(dout), .analog({{6{12'h2BC}}, 12'd3474, ph_code}));
    ds18b20_model #(.T_CONV_NS(750_000_000)) dev (.bus(dq), .pull_low(dev_low),
        .temperature(16'h0191), .connected(1'b1), .corrupt(1'b0));
    assign dq = dev_low ? 1'b0 : 1'bz;
    hd44780_model lcd (.en(lcd_en), .rs(lcd_rs), .rw(lcd_rw), .data(lcd_data));

    initial begin
        #1000 key_n = 1;
        #1_400_000_000;
        $display("  1.4 s |%s|%s|", lcd.line(7'h00), lcd.line(7'h40));
        check(lcd.line(7'h00) === "pH  7.00   25.1C" && lcd.line(7'h40) === "NTU    7    SAFE", "first readings");
        check(safe && !unsafe && fault == 0, "safe");
        ph_code = 2069 + 447;                                 // pH 4.00
        #1_200_000_000;
        $display("  2.6 s |%s|%s|", lcd.line(7'h00), lcd.line(7'h40));
        check(lcd.line(7'h00) === "pH  4.00   25.1C" && lcd.line(7'h40) === "NTU    7  UNSAFE", "new readings");
        check(unsafe && alarm === 3'b001 && fault == 0, "unsafe");
        check(dev.conversions == 3, "one temperature conversion a second");
        check(adc.violations == 0 && dev.violations == 0 && lcd.violations == 0, "bus timing");
        finish_test("board_timing");
    end
endmodule
