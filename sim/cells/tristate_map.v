// Yosys leaves the one three-state output of this design (OW_DQ) as its own cell, and a few inverters
// and multiplexers. This turns them into cells of the chip too.
module \$_TBUF_ (input A, E, output Y);
    cycloneive_io_obuf _TECHMAP_REPLACE_ (.i(A), .oe(E), .o(Y));
endmodule

module \$not (A, Y);
    parameter A_SIGNED = 0;
    parameter A_WIDTH  = 1;
    parameter Y_WIDTH  = 1;
    input A;
    output Y;
    wire _TECHMAP_FAIL_ = A_WIDTH != 1 || Y_WIDTH != 1;
    cycloneive_lcell_comb #(.lut_mask(16'h5555), .sum_lutc_input("datac")) _TECHMAP_REPLACE_ (
        .dataa(A), .datab(1'b1), .datac(1'b1), .datad(1'b1), .cin(1'b0), .combout(Y), .cout());
endmodule

module \$mux (A, B, S, Y);
    parameter WIDTH = 1;
    input A, B, S;
    output Y;
    wire _TECHMAP_FAIL_ = WIDTH != 1;
    cycloneive_lcell_comb #(.lut_mask(16'hCACA), .sum_lutc_input("datac")) _TECHMAP_REPLACE_ (
        .dataa(A), .datab(B), .datac(S), .datad(1'b1), .cin(1'b0), .combout(Y), .cout());
endmodule
