`timescale 1ns / 1ns
module tb_adc_spi_ctrl;
    `include "check.vh"
    reg clk = 0, rst_n = 0, start = 0;
    reg [2:0] channel = 0;
    reg [95:0] analog = 0;
    wire busy, done, cs_n, sclk, din, dout;
    wire [11:0] data;
    integer i, seed = 1;

    always #10 clk = ~clk;

    wire dout_s;
    sync_2ff #(.RESET_VALUE(1'b1)) u_sync (.clk(clk), .rst_n(rst_n), .d(dout), .q(dout_s));
    adc_spi_ctrl dut (.clk(clk), .rst_n(rst_n), .start(start), .channel(channel), .busy(busy),
        .done(done), .data(data), .adc_cs_n(cs_n), .adc_sclk(sclk), .adc_din(din), .adc_dout(dout_s));
    pullup (dout);
    mcp3208_model adc (.cs_n(cs_n), .sclk(sclk), .din(din), .dout(dout), .analog(analog));

    task convert(input [2:0] ch);
        begin
            @(negedge clk) channel = ch; start = 1;
            @(negedge clk) start = 0;
            // Changing the request while busy must not matter.
            channel = ~ch;
            repeat (40) @(negedge clk);
            start = 1; @(negedge clk) start = 0;
            @(posedge done); @(negedge clk);
            check(data === analog[12 * ch +: 12], "conversion result");
        end
    endtask

    initial begin
        repeat (4) @(negedge clk);
        rst_n = 1;
        repeat (50) @(negedge clk);
        analog = {12'h800, 12'h001, 12'hFFF, 12'h000, 12'hAAA, 12'h555, 12'h123, 12'hFED};
        for (i = 0; i < 8; i = i + 1) convert(i[2:0]);
        for (i = 0; i < 200; i = i + 1) begin
            analog = {$random(seed), $random(seed), $random(seed)};
            convert($random(seed));
        end
        check(!busy && cs_n && !sclk, "idle levels");
        check(adc.violations == 0, "ADC timing");
        finish_test("adc_spi_ctrl");
    end
    initial #50_000_000 begin $display("FAIL adc_spi_ctrl: timeout"); $fatal(1); end
endmodule
