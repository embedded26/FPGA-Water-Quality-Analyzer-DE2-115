`timescale 1ns / 1ns
module tb_temp_if;
    `include "check.vh"
    localparam CONV_US = 2000;
    reg clk = 0, rst_n = 0, connected = 1, corrupt = 0, shorted = 0;
    reg [15:0] temperature = 0;
    wire ow_low, dev_low, valid, error, bus_s;
    wire signed [15:0] t;
    integer n_valid = 0, n_error = 0;

    always #50 clk = ~clk;                                    // 10 MHz

    wire bus = !(ow_low || dev_low || shorted);
    sync_2ff #(.RESET_VALUE(1'b1)) u_sync (.clk(clk), .rst_n(rst_n), .d(bus), .q(bus_s));
    temp_if #(.CLK_HZ(10_000_000), .T_CONV_US(CONV_US), .T_PAUSE_US(300)) dut (.clk(clk), .rst_n(rst_n),
        .ow_in(bus_s), .ow_low(ow_low), .valid(valid), .error(error), .temp_x10(t));
    ds18b20_model #(.T_CONV_NS(CONV_US * 1000)) dev (.bus(bus), .pull_low(dev_low),
        .temperature(temperature), .connected(connected), .corrupt(corrupt));

    always @(posedge clk) begin
        if (valid) n_valid = n_valid + 1;
        if (error) n_error = n_error + 1;
    end

    task measure(input [15:0] raw, input expect_ok, input signed [15:0] expected);
        integer v0, e0;
        begin
            temperature = raw; v0 = n_valid; e0 = n_error;
            wait (n_valid + n_error != v0 + e0);
            @(negedge clk);
            check((n_valid == v0 + 1) == expect_ok, expect_ok ? "good reading accepted" : "bad reading rejected");
            if (expect_ok) check(t === expected, "temperature value");
        end
    endtask

    initial begin
        // Maxim application note 27: CRC of 02 1C B8 01 00 00 00 is A2.
        check(dev.crc8(64'h00_00_00_00_01_B8_1C_02, 7) == 8'hA2, "CRC reference");
        repeat (4) @(negedge clk);
        rst_n = 1;
        // DS18B20 datasheet, temperature/data relationship, rounded to 0.1 C
        measure(16'h07D0, 1, 1250);
        measure(16'h0191, 1, 251);
        measure(16'h00A2, 1, 101);
        measure(16'h0008, 1, 5);
        measure(16'h0000, 1, 0);
        measure(16'hFFF8, 1, -5);
        measure(16'hFF5E, 1, -101);
        measure(16'hFE6F, 1, -251);
        measure(16'hFC90, 1, -550);
        measure(16'h0550, 0, 0);                              // power-on value
        corrupt = 1;   measure(16'h0191, 0, 0); corrupt = 0;
        measure(16'h0191, 1, 251);                            // recovers
        connected = 0; measure(16'h0191, 0, 0); connected = 1;
        measure(16'h0140, 1, 200);
        shorted = 1;   measure(16'h0191, 0, 0); shorted = 0;
        measure(16'h0191, 1, 251);
        check(dev.violations == 0, "1-Wire protocol");
        finish_test("temp_if");
    end
    initial #400_000_000 begin $display("FAIL temp_if: timeout"); $fatal(1); end
endmodule
