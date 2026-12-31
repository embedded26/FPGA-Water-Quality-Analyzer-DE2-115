`timescale 1ns / 1ns
module tb_avg_filter;
    `include "check.vh"
    reg clk = 0, rst_n = 0, in_valid = 0;
    reg [11:0] in_data = 0;
    wire out_valid;
    wire [11:0] out_data;
    reg in_ok = 1;
    wire out_ok;
    integer i, k, sum, bad, seed = 7, results = 0;

    always #10 clk = ~clk;
    avg_filter #(.WIDTH(12), .LOG2_N(4)) dut (.clk(clk), .rst_n(rst_n), .in_valid(in_valid),
        .in_data(in_data), .in_ok(in_ok), .out_valid(out_valid), .out_data(out_data), .out_ok(out_ok));

    always @(posedge clk) if (out_valid) results = results + 1;

    // mode 0: zero, 1: full scale, 2: random
    task block(input integer mode);
        begin
            sum = 0;
            bad = $random(seed) & 31;                          // one bad sample, or none from 16 on
            for (k = 0; k < 16; k = k + 1) begin
                @(negedge clk);
                in_valid = 1;
                in_ok = (k != bad);
                in_data = (mode == 0) ? 12'd0 : (mode == 1) ? 12'hFFF : $random(seed);
                sum = sum + in_data;
                @(negedge clk) in_valid = 0;
                if (k < 15) check(!out_valid, "early result");
                else begin
                    check(out_valid && out_data === (sum + 8) / 16, "average");
                    check(out_ok === (bad > 15), "one bad sample spoils its average and no other");
                end
                repeat (k % 3) @(negedge clk);
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        block(0); block(1);
        for (i = 0; i < 100; i = i + 1) block(2);
        @(negedge clk);
        check(results == 102, "number of results");
        finish_test("avg_filter");
    end
endmodule
