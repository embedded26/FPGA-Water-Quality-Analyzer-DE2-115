`timescale 1ns / 1ns
// The whole design at its board pins, with models of the ADC, the temperature
// sensor and the LCD. Waits are shortened, the bus timing is real.
module tb_de2_115_top;
    `include "check.vh"
    localparam CONV_US = 1000;
    reg clk = 0, key_n = 0;
    reg [11:0] ph_code = 2069, turb_code = 3474;
    reg [15:0] temperature = 16'h0191;
    reg adc_connected = 1, temp_connected = 1;
    wire cs_n, sclk, din, dout, model_dout, lcd_rs, lcd_rw, lcd_en, lcd_on, lcd_blon, safe, unsafe;
    wire [7:0] lcd_data;
    wire [2:0] alarm, fault;
    wire [6:0] h0, h1, h2, h3, h4, h5, h6, h7;
    tri1 dq;
    wire dev_low;
    integer i;

    always #50 clk = ~clk;                                    // 10 MHz

`ifdef GATE_LEVEL
    de2_115_top dut (                                         // the Makefile sets the same values
`else
    de2_115_top #(.CLK_HZ(10_000_000), .SAMPLE_HZ(20_000), .LOG2_AVG(3), .T_CONV_US(CONV_US),
                  .T_PAUSE_US(200), .T_POWER_US(16_000)) dut (
`endif
        .CLOCK_50(clk), .KEY0_N(key_n), .ADC_CS_N(cs_n), .ADC_SCLK(sclk), .ADC_DIN(din), .ADC_DOUT(dout),
        .OW_DQ(dq), .HEX0(h0), .HEX1(h1), .HEX2(h2), .HEX3(h3), .HEX4(h4), .HEX5(h5), .HEX6(h6), .HEX7(h7),
        .LCD_DATA(lcd_data), .LCD_RS(lcd_rs), .LCD_RW(lcd_rw), .LCD_EN(lcd_en), .LCD_ON(lcd_on),
        .LCD_BLON(lcd_blon), .LEDG_SAFE(safe), .LEDR_UNSAFE(unsafe), .LEDR_ALARM(alarm), .LEDR_FAULT(fault));

    // Channels that the design should never read give an obviously wrong value.
    mcp3208_model adc (.cs_n(cs_n), .sclk(sclk), .din(din), .dout(model_dout),
        .analog({{6{12'h2BC}}, turb_code, ph_code}));
    // A loose wire is open in 'loose' of every 16 conversions.
    integer conversion = 0, loose = 0;
    always @(negedge cs_n) conversion = conversion + 1;
    assign dout = (adc_connected && conversion % 16 >= loose) ? model_dout : 1'bz;
    pullup (dout);

    ds18b20_model #(.T_CONV_NS(CONV_US * 1000)) dev (.bus(dq), .pull_low(dev_low),
        .temperature(temperature), .connected(temp_connected), .corrupt(1'b0));
    assign dq = dev_low ? 1'b0 : 1'bz;

    hd44780_model lcd (.en(lcd_en), .rs(lcd_rs), .rw(lcd_rw), .data(lcd_data));

    // Written separately from seg7.v, from the segment letters a to g.
    function [7:0] digit(input [6:0] seg_n);
        case (~seg_n)
            7'h3F: digit = "0"; 7'h06: digit = "1"; 7'h5B: digit = "2"; 7'h4F: digit = "3";
            7'h66: digit = "4"; 7'h6D: digit = "5"; 7'h7D: digit = "6"; 7'h07: digit = "7";
            7'h7F: digit = "8"; 7'h6F: digit = "9"; 7'h40: digit = "-"; 7'h00: digit = " ";
            default: digit = "?";
        endcase
    endfunction
    wire [63:0] hex = {digit(h7), digit(h6), digit(h5), digit(h4), digit(h3), digit(h2), digit(h1), digit(h0)};

    // Waits for new readings and two full LCD refreshes, then compares everything.
    task expect_display(input [127:0] line1, input [127:0] line2, input [63:0] digits,
                        input [2:0] want_alarm, input [2:0] want_fault);
        begin
            #16_000_000;
            $display("  LCD |%s|%s|  HEX |%s|", lcd.line(7'h00), lcd.line(7'h40), hex);
            check(lcd.line(7'h00) === line1, "LCD line 1");
            check(lcd.line(7'h40) === line2, "LCD line 2");
            check(hex === digits, "seven-segment digits");
            check(alarm === want_alarm, "alarm LEDs");
            check(fault === want_fault, "fault LEDs");
            check(safe === (want_alarm == 0 && want_fault == 0), "safe LED");
            check(unsafe === (want_alarm != 0 && want_fault == 0), "unsafe LED");
        end
    endtask

    initial begin
        #1000 key_n = 1;
        #1_000 check(!safe && !unsafe, "no verdict before the first readings");
        #22_000_000;
        // 2.5 V is pH 7.00. 4.2 V is close to clear water.
        expect_display("pH  7.00   25.1C", "NTU    7    SAFE", " 700   7", 3'b000, 3'b000);
        ph_code = 2069 + 447;                                 // 3 pH units lower
        expect_display("pH  4.00   25.1C", "NTU    7  UNSAFE", " 400   7", 3'b001, 3'b000);
        ph_code = 2069 - 447; turb_code = 2482;               // pH 10, 3.0 V
        expect_display("pH 10.00   25.1C", "NTU 2791  UNSAFE", "10002791", 3'b011, 3'b000);
        ph_code = 2069; turb_code = 3474; temperature = 16'hFF5E;
        expect_display("pH  7.00 - 10.1C", "NTU    7  UNSAFE", " 700   7", 3'b100, 3'b000);
        temperature = 16'h0191; temp_connected = 0;
        expect_display("pH  7.00   --.-C", "NTU    7   FAULT", " 700   7", 3'b000, 3'b100);
        temp_connected = 1; adc_connected = 0;
        expect_display("pH  -.--   25.1C", "NTU   --   FAULT", " ---  --", 3'b000, 3'b011);
        adc_connected = 1;
        expect_display("pH  7.00   25.1C", "NTU    7    SAFE", " 700   7", 3'b000, 3'b000);
        // pH 10 and muddy water, but one conversion in eight finds the wire open. The average alone looks fine.
        ph_code = 1622; turb_code = 3474; loose = 2;
        expect_display("pH  -.--   25.1C", "NTU   --   FAULT", " ---  --", 3'b000, 3'b011);
        loose = 0; ph_code = 2069;
        expect_display("pH  7.00   25.1C", "NTU    7    SAFE", " 700   7", 3'b000, 3'b000);
        check(lcd_on && lcd_blon && lcd.display_on, "LCD switched on");
        check(adc.violations == 0, "ADC timing");
        check(dev.violations == 0 && dev.conversions > 5, "1-Wire protocol");
        check(lcd.violations == 0, "LCD timing");
        // Reset in the middle of operation: no stale verdict.
        key_n = 0; #1000;
        check(!safe && !unsafe && fault === 3'b000 && cs_n, "reset clears the verdict");
        finish_test("de2_115_top");
    end
endmodule
