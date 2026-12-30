// Maps adders, subtractors and comparisons to the carry chains of the Cyclone IV E logic cells, as
// Quartus does. The Intel flow of Yosys builds them from plain look-up tables, which are far slower.
//   sum = a ^ b ^ carry-in (upper half of the mask), carry-out = majority (lower half)
(* techmap_celltype = "$alu" *)
module _80_cycloneive_alu (A, B, CI, BI, X, Y, CO);
    parameter A_SIGNED = 0;
    parameter B_SIGNED = 0;
    parameter A_WIDTH  = 1;
    parameter B_WIDTH  = 1;
    parameter Y_WIDTH  = 1;

    (* force_downto *) input  [A_WIDTH-1:0] A;
    (* force_downto *) input  [B_WIDTH-1:0] B;
    input CI, BI;
    (* force_downto *) output [Y_WIDTH-1:0] X, Y, CO;

    wire _TECHMAP_FAIL_ = Y_WIDTH <= 2;

    (* force_downto *) wire [Y_WIDTH-1:0] a_ext, b_ext;
    \$pos #(.A_SIGNED(A_SIGNED), .A_WIDTH(A_WIDTH), .Y_WIDTH(Y_WIDTH)) ext_a (.A(A), .Y(a_ext));
    \$pos #(.A_SIGNED(B_SIGNED), .A_WIDTH(B_WIDTH), .Y_WIDTH(Y_WIDTH)) ext_b (.A(B), .Y(b_ext));

    (* force_downto *) wire [Y_WIDTH-1:0] b_in = BI ? ~b_ext : b_ext;
    (* force_downto *) wire [Y_WIDTH:0]   carry;

    // The first cell of a chain only turns the carry-in, an ordinary signal, into a carry.
    cycloneive_lcell_comb #(.lut_mask(16'hAAAA), .sum_lutc_input("cin")) start (
        .dataa(CI), .datab(1'b1), .datac(1'b1), .datad(1'b1), .cin(1'b0), .combout(), .cout(carry[0]));

    genvar i;
    generate for (i = 0; i < Y_WIDTH; i = i + 1) begin : bits
        wire carry_out;
        cycloneive_lcell_comb #(.lut_mask(16'h96E8), .sum_lutc_input("cin")) sum (
            .dataa(a_ext[i]), .datab(b_in[i]), .datac(1'b1), .datad(1'b1),
            .cin(carry[i]), .combout(Y[i]), .cout(carry[i+1]));
        // The carry-out as an ordinary signal. Only comparisons use it, at their last bit.
        cycloneive_lcell_comb #(.lut_mask(16'hF0F0), .sum_lutc_input("cin")) out (
            .dataa(1'b1), .datab(1'b1), .datac(1'b1), .datad(1'b1),
            .cin(carry[i+1]), .combout(CO[i]), .cout());
    end endgenerate

    assign X = a_ext ^ b_in;
endmodule
