`timescale 1ns / 1ns
// Compares both default calibrations with the sensor formulas in floating point,
// for every ADC code that is not treated as a broken sensor.
module tb_scale_calib;
    `include "check.vh"
    reg clk = 0, rst_n = 0, in_valid = 0;
    reg [11:0] x = 0;
    wire ph_v, tu_v;
    wire signed [15:0] ph, tu;
    integer code, lat;
    real v, ph_ref, tu_ref;

    always #10 clk = ~clk;

    // The averages inside the core are driven directly, so the scaling is tested
    // with exactly the constants that the design uses.
    water_quality_core core (.clk(clk), .rst_n(rst_n), .adc_dout(1'b1), .ow_in(1'b1));
    assign ph_v = core.ph_valid;
    assign tu_v = core.turb_valid;
    assign ph   = core.ph_x100;
    assign tu   = core.turb_ntu;
    initial begin
        force core.ph_avg = x;
        force core.turb_avg = x;
        force core.ph_raw_ok = 1'b1;
        force core.turb_raw_ok = 1'b1;
        force core.ph_avg_valid = in_valid;
        force core.turb_avg_valid = in_valid;
    end

    function real limit(input real a, input real lo, input real hi);
        limit = (a < lo) ? lo : (a > hi) ? hi : a;
    endfunction
    function real err(input real a, input real b);
        err = (a > b) ? a - b : b - a;
    endfunction

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        for (code = 9; code < 4087; code = code + 1) begin
            @(negedge clk) x = code; in_valid = 1;
            @(negedge clk) in_valid = 0; x = ~code;          // must have been captured
            lat = 1;
            while (!ph_v && lat < 20) begin @(negedge clk); lat = lat + 1; end
            v = code * 3.3 / 4096.0 * 1.5;                   // volts at the sensor
            ph_ref = limit(700.0 + (2.5 - v) / 0.18 * 100.0, 0.0, 1400.0);
            tu_ref = (v < 2.5625) ? 3000.0
                   : limit(-1120.4 * v * v + 5742.3 * v - 4352.9, 0.0, 3000.0);
            check(lat == 5 && tu_v, "latency");
            check(err(ph, ph_ref) <= 0.51, "pH scaling");
            check(err(tu, tu_ref) <= 0.80, "turbidity scaling");
        end
        finish_test("scale_calib");
    end
endmodule
