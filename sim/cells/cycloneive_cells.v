`timescale 1ns / 1ns
// The two Cyclone IV E cells that Yosys maps this design to, without delays. The register has the
// clear, preset, enable and load inputs of the chip, which the model that comes with Yosys leaves out.

module cycloneive_lcell_comb #(
    parameter [15:0] lut_mask       = 16'hFFFF,
    parameter        sum_lutc_input = "datac",   // "cin": the third LUT input is the carry
    parameter        dont_touch     = "off",
    parameter        lpm_type       = "cycloneive_lcell_comb"
) (
    input  wire dataa, datab, datac, datad, cin,
    output wire combout, cout
);
    wire third = (sum_lutc_input == "cin") ? cin : datac;
    assign combout = lut_mask[{datad, third, datab, dataa}];
    assign cout    = lut_mask[{1'b0, cin, datab, dataa}];
endmodule

module dffeas #(
    parameter power_up      = "low",
    parameter is_wysiwyg    = "TRUE",
    parameter x_on_violation = "on",
    parameter lpm_type      = "dffeas"
) (
    input  wire d, clk, clrn, prn, ena, asdata, aload, sclr, sload,
    output reg  q
);
    initial q = (power_up == "high");

    always @(posedge clk or negedge clrn or negedge prn or posedge aload)
        if (!clrn)      q <= 1'b0;
        else if (!prn)  q <= 1'b1;
        else if (aload) q <= asdata;
        else if (ena)   q <= sclr ? 1'b0 : sload ? asdata : d;
endmodule

module cycloneive_io_obuf #(
    parameter open_drain_output = "false",
    parameter bus_hold          = "false",
    parameter lpm_type          = "cycloneive_io_obuf"
) (
    input  wire i, oe,
    output wire o
);
    assign o = oe ? i : 1'bz;
endmodule
