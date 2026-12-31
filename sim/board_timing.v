`timescale 1ns / 1ns
// A DE2-115 board with the FPGA configured from the Quartus project, the sensors on the GPIO header
// and the display. Runs with the real 50 MHz clock, averaging and waiting times (make board).
// The other testbenches shorten the waits.
//
// fpga.vh is generated from the pin assignments of the Quartus project. The nets below have the names
// from the user manual of the board, so nothing here depends on what the project says.
module board_timing;
    `include "check.vh"
    reg        CLOCK_50 = 0;
    reg  [0:0] KEY = 0;
    wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7;
    wire [7:0] LCD_DATA;
    wire       LCD_EN, LCD_RW, LCD_RS, LCD_ON, LCD_BLON;
    wire [0:0] LEDG;
    wire [6:0] LEDR;
    wire       GPIO_0, GPIO_1, GPIO_2, GPIO_3, GPIO_4;        // single nets, because Verilator needs that
    wire       GPIO_5, GPIO_6, GPIO_7, GPIO_8, GPIO_9;        // for the two-way 1-Wire bus

    always #10 CLOCK_50 = ~CLOCK_50;                          // the oscillator on the board

    `include "fpga.vh"

    // What the user wires to the GPIO header, see the table in README.md.
    reg [11:0] ph_code = 2069, turb_code = 3474;              // 2.5 V is pH 7.00, 4.2 V is clear water
    reg        adc_connected = 1, temp_connected = 1;
    wire       adc_out, sensor_low;

    mcp3208_model adc (.cs_n(GPIO_0), .sclk(GPIO_1), .din(GPIO_2), .dout(adc_out),
        .analog({{6{12'h2BC}}, turb_code, ph_code}));
    // With 'loose' set, the wire is open for one conversion in 16 of each channel.
    integer    conversion = 0;
    reg        loose = 0;
    always @(negedge GPIO_0) conversion = conversion + 1;
    assign GPIO_3 = (adc_connected && !(loose && conversion % 32 < 2)) ? adc_out : 1'bz;

    ds18b20_model #(.T_CONV_NS(750_000_000)) sensor (.bus(GPIO_4), .pull_low(sensor_low),
        .temperature(16'h0191), .connected(temp_connected), .corrupt(1'b0));
    assign GPIO_4 = sensor_low ? 1'b0 : 1'bz;
    pullup (GPIO_4);                                         // the 4.7 kohm resistor

    hd44780_model lcd (.en(LCD_EN), .rs(LCD_RS), .rw(LCD_RW), .data(LCD_DATA));

    function [7:0] digit(input [6:0] seg_n);                  // segments a to g light when low
        case (~seg_n)
            7'h3F: digit = "0"; 7'h06: digit = "1"; 7'h5B: digit = "2"; 7'h4F: digit = "3";
            7'h66: digit = "4"; 7'h6D: digit = "5"; 7'h7D: digit = "6"; 7'h07: digit = "7";
            7'h7F: digit = "8"; 7'h6F: digit = "9"; 7'h40: digit = "-"; 7'h00: digit = " ";
            default: digit = "?";
        endcase
    endfunction
    wire [63:0] hex = {digit(HEX7), digit(HEX6), digit(HEX5), digit(HEX4),
                       digit(HEX3), digit(HEX2), digit(HEX1), digit(HEX0)};

    // LEDR[6:4] sensor fault, LEDR[3:1] outside the limits, LEDR[0] unsafe
    task expect_board(input [8*28-1:0] what, input [127:0] line1, input [127:0] line2, input [63:0] digits,
                      input green, input [6:0] red);
        begin
            $display("%4d ms  %0s", $time / 1_000_000, what);
            $display("         LCD |%s|  digits |%s|  LEDG0 %b", lcd.line(7'h00), hex, LEDG[0]);
            $display("             |%s|                     LEDR6-0 %b", lcd.line(7'h40), LEDR);
            check(lcd.line(7'h00) === line1, "LCD line 1");
            check(lcd.line(7'h40) === line2, "LCD line 2");
            check(hex === digits, "seven-segment digits");
            check(LEDG[0] === green, "green LED");
            check(LEDR === red, "red LEDs");
        end
    endtask

    localparam MS = 1_000_000;

    initial begin
        #1000 KEY[0] = 1;                                     // release the reset button
`ifdef NETLIST
        // Synthesised cells simulate ten times slower than source, so this stops at the first readings.
        // make test-gates takes the same cells through every situation with shortened waits.
        #(1100 * MS);
        expect_board("switched on", "pH  7.00   25.1C", "NTU    7    SAFE", " 700   7", 1, 7'b000_000_0);
        check(sensor.conversions == 1, "one temperature conversion");
`else
        #(1400 * MS);
        expect_board("switched on", "pH  7.00   25.1C", "NTU    7    SAFE", " 700   7", 1, 7'b000_000_0);
        ph_code = 2069 + 447;
        #(1200 * MS);
        expect_board("acid, pH 4", "pH  4.00   25.1C", "NTU    7  UNSAFE", " 400   7", 0, 7'b000_001_1);
        check(sensor.conversions == 3, "one temperature conversion a second");
        ph_code = 2069; turb_code = 2482;                     // 3.0 V
        #(1200 * MS);                                         // an average takes up to half a second
        expect_board("muddy water", "pH  7.00   25.1C", "NTU 2791  UNSAFE", " 7002791", 0, 7'b000_010_1);
        turb_code = 3474; adc_connected = 0; temp_connected = 0;
        #(1200 * MS);
        expect_board("all sensors unplugged", "pH  -.--   --.-C", "NTU   --   FAULT", " ---  --", 0, 7'b111_000_0);
        adc_connected = 1; temp_connected = 1;
        #(2100 * MS);
        expect_board("sensors back", "pH  7.00   25.1C", "NTU    7    SAFE", " 700   7", 1, 7'b000_000_0);
        ph_code = 1838; loose = 1;                            // pH 8.55, and the average alone says 7.60
        #(1200 * MS);
        expect_board("loose ADC wire", "pH  -.--   25.1C", "NTU   --   FAULT", " ---  --", 0, 7'b011_000_0);
        ph_code = 2069; loose = 0;
        #(1200 * MS);
        expect_board("wire fixed", "pH  7.00   25.1C", "NTU    7    SAFE", " 700   7", 1, 7'b000_000_0);
`endif
        check(LCD_ON === 1 && LCD_BLON === 1 && lcd.display_on, "LCD switched on");
        check(adc.violations == 0 && sensor.violations == 0 && lcd.violations == 0, "timing at the sensors and the LCD");
        KEY[0] = 0;
        #1000 check(LEDG[0] === 0 && LEDR === 0 && GPIO_0 === 1, "reset button");
        finish_test("board_timing");
    end
endmodule
