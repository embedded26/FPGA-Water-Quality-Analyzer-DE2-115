// Writes 32 characters to a 16x2 HD44780-compatible LCD, again and again.
// It never reads the busy flag. Every step waits longer than the datasheet asks.
module lcd_ctrl #(
    parameter CLK_HZ     = 50_000_000,
    parameter T_POWER_US = 50_000,       // wait after power-up
    parameter T_CLEAR_US = 5_000,        // clear display and first two function sets
    parameter T_CHAR_US  = 50            // every other command and character
) (
    input  wire       clk,
    input  wire       rst_n,
    output reg  [4:0] char_idx,          // 0-15 top line, 16-31 bottom line
    input  wire [7:0] char_code,         // character for char_idx
    output reg  [7:0] lcd_data,
    output reg        lcd_rs,
    output wire       lcd_rw,
    output reg        lcd_en
);
    localparam CLKS_PER_US = CLK_HZ / 1_000_000;

    // Steps 0-6: initialisation. 7: line 1 address, 8-23 text,
    // 24: line 2 address, 25-40 text, then back to 7.
    localparam STEP_LINE1 = 6'd7, STEP_LINE2 = 6'd24, STEP_LAST = 6'd40;

    reg [15:0] div;
    reg [16:0] us;
    reg [5:0]  step;
    reg        powered;

    wire tick    = (div == CLKS_PER_US - 1);
    wire is_text = (step > STEP_LINE1) && (step != STEP_LINE2);
    wire is_slow = (step <= 6'd1) || (step == 6'd4);

    wire [5:0] text_pos = (step < STEP_LINE2) ? step - 6'd8 : step - 6'd9;
    assign lcd_rw   = 1'b0;

    reg [7:0] cmd;
    always @(*) begin
        case (step)
            6'd0, 6'd1, 6'd2: cmd = 8'h38;   // 8-bit bus, two lines (sent three times)
            6'd3:             cmd = 8'h08;   // display off
            6'd4:             cmd = 8'h01;   // clear
            6'd5:             cmd = 8'h06;   // move right after each character
            6'd6:             cmd = 8'h0C;   // display on, no cursor
            STEP_LINE1:       cmd = 8'h80;
            default:          cmd = 8'hC0;
        endcase
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            div      <= 16'd0;
            us       <= 17'd0;
            step     <= 6'd0;
            char_idx <= 5'd0;
            powered  <= 1'b0;
            lcd_data <= 8'h00;
            lcd_rs   <= 1'b0;
            lcd_en   <= 1'b0;
        end else begin
            // Registered to keep the path through the character selection short. The character is
            // needed 1 us after step changes at the earliest.
            char_idx <= text_pos[4:0];
            div <= tick ? 16'd0 : div + 16'd1;
            if (tick) begin
                us <= us + 17'd1;
                if (!powered) begin
                    if (us == T_POWER_US - 1) begin
                        powered <= 1'b1;
                        us      <= 17'd0;
                    end
                end else begin
                    // 1 us set-up, 1 us enable pulse, then the execution time
                    if (us == 17'd0) begin
                        lcd_rs   <= is_text;
                        lcd_data <= is_text ? char_code : cmd;
                    end
                    if (us == 17'd1) lcd_en <= 1'b1;
                    if (us == 17'd2) lcd_en <= 1'b0;
                    if (us == (is_slow ? T_CLEAR_US : T_CHAR_US) + 2) begin
                        us   <= 17'd0;
                        step <= (step == STEP_LAST) ? STEP_LINE1 : step + 6'd1;
                    end
                end
            end
        end
    end
endmodule
