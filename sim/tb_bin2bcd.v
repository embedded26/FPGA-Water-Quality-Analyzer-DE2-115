`timescale 1ns / 1ns
module tb_bin2bcd;
    `include "check.vh"
    reg clk = 0, rst_n = 0, start = 0;
    reg [13:0] bin = 0;
    wire done;
    wire [15:0] bcd;
    integer i;

    always #10 clk = ~clk;
    bin2bcd dut (.clk(clk), .rst_n(rst_n), .start(start), .bin(bin), .done(done), .bcd(bcd));

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        for (i = 0; i < 10000; i = i + 1) begin
            @(negedge clk) bin = i; start = 1;
            @(negedge clk) start = 0;
            @(posedge done); @(negedge clk);
            check(bcd[15:12] * 1000 + bcd[11:8] * 100 + bcd[7:4] * 10 + bcd[3:0] == i
                  && bcd[11:8] < 10 && bcd[7:4] < 10 && bcd[3:0] < 10, "digits");
        end
        finish_test("bin2bcd");
    end
endmodule
