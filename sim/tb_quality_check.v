`timescale 1ns / 1ns
module tb_quality_check;
    `include "check.vh"
    localparam WAIT = 0, SAFE = 1, UNSAFE = 2, FAULT = 3;
    reg clk = 0, rst_n = 0;
    reg pv = 0, uv = 0, tv = 0;
    reg signed [15:0] ph = 0, tu = 0, te = 0;
    reg [2:0] fault = 0;
    wire [2:0] alarm;
    wire [1:0] status;

    always #10 clk = ~clk;
    quality_check dut (.clk(clk), .rst_n(rst_n), .ph_valid(pv), .ph_x100(ph), .turb_valid(uv), .turb_ntu(tu),
        .temp_valid(tv), .temp_x10(te), .fault(fault), .alarm(alarm), .status(status));

    task put(input integer which, input signed [15:0] value, input [2:0] want_alarm, input [1:0] want);
        begin
            @(negedge clk);
            case (which)
                0: begin ph = value; pv = 1; end
                1: begin tu = value; uv = 1; end
                2: begin te = value; tv = 1; end
            endcase
            @(negedge clk) {pv, uv, tv} = 3'b000;
            repeat (2) @(negedge clk);
            check(alarm === want_alarm, "alarm");
            check(status === want, "status");
        end
    endtask

    task set_fault(input [2:0] f, input [1:0] want);
        begin
            @(negedge clk) fault = f;
            repeat (2) @(negedge clk);
            check(status === want, "status with fault");
        end
    endtask

    // As in the core: the fault goes one clock after the good reading
    task return_with(input signed [15:0] value, input want_alarm, input [1:0] want);
        begin
            @(negedge clk) ph = value;
            pv = 1;
            @(negedge clk) pv = 0;
            fault[0] = 0;
            repeat (3) begin
                @(negedge clk);
                check(alarm[0] === want_alarm, "alarm after the fault");
                check(status === want, "status after the fault");
            end
        end
    endtask

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        repeat (2) @(negedge clk);
        check(status === WAIT, "waits after reset");
        put(0, 700, 3'b000, WAIT);
        put(1, 10,  3'b000, WAIT);
        put(2, 250, 3'b000, SAFE);                            // all three reported
        // pH limits and hysteresis
        put(0, 850, 3'b000, SAFE);   put(0, 851, 3'b001, UNSAFE);
        put(0, 841, 3'b001, UNSAFE); put(0, 840, 3'b000, SAFE);
        put(0, 650, 3'b000, SAFE);   put(0, 649, 3'b001, UNSAFE);
        put(0, 659, 3'b001, UNSAFE); put(0, 660, 3'b000, SAFE);
        // Turbidity has only an upper limit
        put(1, 0,  3'b000, SAFE);    put(1, 50, 3'b000, SAFE);
        put(1, 51, 3'b010, UNSAFE);  put(1, 41, 3'b010, UNSAFE);
        put(1, 40, 3'b000, SAFE);
        // Temperature, with negative values
        put(2, 351, 3'b100, UNSAFE); put(2, 345, 3'b000, SAFE);
        put(2, -1, 3'b100, UNSAFE);  put(2, 4, 3'b100, UNSAFE);
        put(2, 5, 3'b000, SAFE);
        // One good reading must not hide another bad one
        put(0, 900, 3'b001, UNSAFE); put(1, 10, 3'b001, UNSAFE);
        // A fault wins over everything and never shows SAFE
        set_fault(3'b010, FAULT);
        put(0, 700, 3'b000, FAULT);
        set_fault(3'b000, SAFE);
        // A fault also clears the alarm of the same sensor, and only that one
        put(0, 900, 3'b001, UNSAFE); put(1, 60, 3'b011, UNSAFE);
        set_fault(3'b001, FAULT);
        check(alarm === 3'b010, "fault clears its own alarm");
        // The reading that ends a fault is judged at once, without the old hysteresis
        put(1, 10, 3'b000, FAULT);
        return_with(900, 1, UNSAFE);
        set_fault(3'b001, FAULT);
        return_with(845, 0, SAFE);
        finish_test("quality_check");
    end
endmodule
