// Formats the readings for the LCD and the eight seven-segment digits.
//
//   LCD line 1:  "pH  7.00   25.1C"        HEX7-4: pH in hundredths, " 700"
//   LCD line 2:  "NTU   12    SAFE"        HEX3-0: turbidity in NTU, "  12"
//
// The DE2-115 digits have no usable decimal point, so pH is shown times 100.
// A reading with a sensor fault, or not taken yet, is shown as dashes.
module display_ctrl #(
    parameter CLK_HZ     = 50_000_000,
    parameter T_POWER_US = 50_000
) (
    input  wire               clk,
    input  wire               rst_n,
    input  wire signed [15:0] ph_x100,
    input  wire signed [15:0] turb_ntu,
    input  wire signed [15:0] temp_x10,
    input  wire        [2:0]  show,       // {temperature, turbidity, pH} has a good value
    input  wire        [1:0]  status,
    output wire        [55:0] hex_n,      // {HEX7, ..., HEX0}
    output wire        [7:0]  lcd_data,
    output wire               lcd_rs,
    output wire               lcd_rw,
    output wire               lcd_en
);
    localparam BLANK = 4'hF, DASH = 4'hA;

    // One converter is shared by the three readings.
    reg         start;
    reg  [1:0]  sel;
    reg  [15:0] ph_bcd, turb_bcd, temp_bcd;
    reg         temp_neg, neg_next;
    wire        done;
    wire [15:0] bcd;
    wire [15:0] temp_abs = temp_x10[15] ? -temp_x10 : temp_x10;
    reg  [13:0] bin;

    always @(*) begin
        case (sel)
            2'd0:    bin = ph_x100[13:0];
            2'd1:    bin = turb_ntu[13:0];
            default: bin = temp_abs[13:0];
        endcase
    end

    bin2bcd u_bcd (.clk(clk), .rst_n(rst_n), .start(start), .bin(bin), .done(done), .bcd(bcd));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            start    <= 1'b1;
            sel      <= 2'd0;
            ph_bcd   <= 16'd0;
            turb_bcd <= 16'd0;
            temp_bcd <= 16'd0;
            temp_neg <= 1'b0;
            neg_next <= 1'b0;
        end else begin
            start <= done;
            if (start) neg_next <= temp_x10[15];
            if (done) begin
                case (sel)
                    2'd0: ph_bcd   <= bcd;
                    2'd1: turb_bcd <= bcd;
                    default: begin
                        temp_bcd <= bcd;
                        temp_neg <= neg_next;
                    end
                endcase
                sel <= (sel == 2'd2) ? 2'd0 : sel + 2'd1;
            end
        end
    end

    // Leading zeros become blanks. Digits to the right of the point always show.
    wire ph3_z   = (ph_bcd[15:12] == 4'd0);
    wire tu3_z   = (turb_bcd[15:12] == 4'd0);
    wire tu2_z   = tu3_z && (turb_bcd[11:8] == 4'd0);
    wire tu1_z   = tu2_z && (turb_bcd[7:4] == 4'd0);
    wire te3_z   = (temp_bcd[15:12] == 4'd0);
    wire te2_z   = te3_z && (temp_bcd[11:8] == 4'd0);

    wire [15:0] ph_d   = !show[0] ? {BLANK, {3{DASH}}} :
                         {ph3_z ? BLANK : ph_bcd[15:12], ph_bcd[11:0]};
    wire [15:0] turb_d = !show[1] ? {{2{BLANK}}, {2{DASH}}} :
                         {tu3_z ? BLANK : turb_bcd[15:12], tu2_z ? BLANK : turb_bcd[11:8],
                          tu1_z ? BLANK : turb_bcd[7:4], turb_bcd[3:0]};
    wire [15:0] temp_d = !show[2] ? {BLANK, {3{DASH}}} :
                         {te3_z ? BLANK : temp_bcd[15:12], te2_z ? BLANK : temp_bcd[11:8],
                          temp_bcd[7:0]};

    wire [31:0] hex_codes = {ph_d, turb_d};
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : g_hex
            seg7 u_seg (.code(hex_codes[4*i +: 4]), .seg_n(hex_n[7*i +: 7]));
        end
    endgenerate

    function [7:0] ascii(input [3:0] code);
        case (code)
            BLANK:   ascii = " ";
            DASH:    ascii = "-";
            default: ascii = {4'h3, code};
        endcase
    endfunction

    reg [47:0] status_text;
    always @(*) begin
        case (status)
            2'd0:    status_text = "  WAIT";
            2'd1:    status_text = "  SAFE";
            2'd2:    status_text = "UNSAFE";
            default: status_text = " FAULT";
        endcase
    end

    wire [7:0] temp_sign = (show[2] && temp_neg) ? "-" : " ";
    wire [255:0] text = {
        "pH ", ascii(ph_d[15:12]), ascii(ph_d[11:8]), ".", ascii(ph_d[7:4]), ascii(ph_d[3:0]),
        " ", temp_sign, ascii(temp_d[15:12]), ascii(temp_d[11:8]), ascii(temp_d[7:4]), ".",
        ascii(temp_d[3:0]), "C",
        "NTU ", ascii(turb_d[15:12]), ascii(turb_d[11:8]), ascii(turb_d[7:4]), ascii(turb_d[3:0]),
        "  ", status_text
    };

    wire [4:0] char_idx;
    wire [7:0] char_code = text[8 * (31 - char_idx) +: 8];

    lcd_ctrl #(.CLK_HZ(CLK_HZ), .T_POWER_US(T_POWER_US)) u_lcd (
        .clk(clk), .rst_n(rst_n), .char_idx(char_idx), .char_code(char_code),
        .lcd_data(lcd_data), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_en(lcd_en));
endmodule
