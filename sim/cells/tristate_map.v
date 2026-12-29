// Yosys leaves the one three-state output of this design (OW_DQ) as its own cell.
module \$_TBUF_ (input A, E, output Y);
    cycloneive_io_obuf _TECHMAP_REPLACE_ (.i(A), .oe(E), .o(Y));
endmodule
