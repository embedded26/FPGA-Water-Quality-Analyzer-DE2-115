// DS18B20 temperature sensor on a 1-Wire bus with a single device.
//
// Each measurement: reset, Skip ROM (CCh), Convert T (44h), wait, reset,
// Skip ROM (CCh), Read Scratchpad (BEh), nine bytes. A reading is accepted only
// if the sensor answers both resets, the CRC matches, the fixed bits of the
// configuration register are correct, and the value is not the 85 C that the
// sensor holds after a power dip.
//
// The bus is open drain: ow_low pulls it to 0, otherwise a 4.7 kohm resistor
// pulls it up. The sensor needs its own supply, parasite power is not supported.
module temp_if #(
    parameter CLK_HZ     = 50_000_000,
    parameter T_CONV_US  = 750_000,      // 12-bit conversion time
    parameter T_PAUSE_US = 250_000       // pause between measurements
) (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               ow_in,     // already synchronised to clk
    output reg                ow_low,
    output reg                valid,     // one-cycle pulse, good reading
    output reg                error,     // one-cycle pulse, failed reading
    output reg  signed [15:0] temp_x10   // tenths of a degree C
);
    // 1-Wire slot timing in microseconds
    localparam T_RST_LOW  = 480, T_PRESENCE = 70, T_RST_HIGH = 480;
    localparam T_SLOT     = 70,  T_LOW_1    = 6,  T_LOW_0    = 60, T_SAMPLE = 13;

    localparam CLKS_PER_US = CLK_HZ / 1_000_000;

    localparam S_PAUSE = 3'd0, S_RESET = 3'd1, S_RELEASE = 3'd2, S_WRITE = 3'd3,
               S_CONV  = 3'd4, S_READ  = 3'd5, S_CHECK   = 3'd6;

    reg [2:0]  state;
    reg        reading;                  // 0: start a conversion, 1: read the result
    reg [15:0] div;
    reg [19:0] us;
    reg [6:0]  bit_cnt;
    reg [15:0] tx;
    reg [71:0] rx;
    reg [7:0]  crc;
    reg        present;
    reg        read_bit;

    wire tick = (div == CLKS_PER_US - 1);

    // Maxim CRC-8, x^8 + x^5 + x^4 + 1, least significant bit first
    function [7:0] crc_next(input [7:0] c, input b);
        crc_next = (c[0] ^ b) ? ({1'b0, c[7:1]} ^ 8'h8C) : {1'b0, c[7:1]};
    endfunction

    // rx[7:0] is the first byte received: temperature LSB, then MSB.
    wire signed [15:0] raw     = rx[15:0];
    wire signed [19:0] raw_x10 = raw * 20'sd10 + 20'sd8;
    wire               good    = (crc == 8'd0) && (rx[36:32] == 5'h1F) && (raw != 16'sh0550);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_PAUSE;
            reading  <= 1'b0;
            div      <= 16'd0;
            us       <= 20'd0;
            bit_cnt  <= 7'd0;
            tx       <= 16'd0;
            rx       <= 72'd0;
            crc      <= 8'd0;
            present  <= 1'b0;
            read_bit <= 1'b0;
            ow_low   <= 1'b0;
            valid    <= 1'b0;
            error    <= 1'b0;
            temp_x10 <= 16'sd0;
        end else begin
            valid <= 1'b0;
            error <= 1'b0;
            div   <= tick ? 16'd0 : div + 16'd1;

            if (state == S_CHECK) begin
                state   <= S_PAUSE;
                reading <= 1'b0;
                if (good) begin
                    valid    <= 1'b1;
                    temp_x10 <= raw_x10[19:4];
                end else begin
                    error <= 1'b1;
                end
            end else if (tick) begin
                us <= us + 20'd1;
                case (state)
                    S_PAUSE: if (us == T_PAUSE_US - 1) begin
                        us     <= 20'd0;
                        state  <= S_RESET;
                        ow_low <= 1'b1;
                    end

                    S_RESET: if (us == T_RST_LOW - 1) begin
                        us     <= 20'd0;
                        state  <= S_RELEASE;
                        ow_low <= 1'b0;
                    end

                    // The sensor pulls the bus low, then must let go again. A bus
                    // that is still low at the end is shorted.
                    S_RELEASE: begin
                        if (us == T_PRESENCE - 1) present <= ~ow_in;
                        if (us == T_RST_HIGH - 1) begin
                            us      <= 20'd0;
                            bit_cnt <= 7'd0;
                            if (present && ow_in) begin
                                state  <= S_WRITE;
                                tx     <= reading ? 16'hBECC : 16'h44CC;
                                ow_low <= 1'b1;
                            end else begin
                                state   <= S_PAUSE;
                                reading <= 1'b0;
                                error   <= 1'b1;
                            end
                        end
                    end

                    S_WRITE: begin
                        if (us == (tx[0] ? T_LOW_1 : T_LOW_0) - 1) ow_low <= 1'b0;
                        if (us == T_SLOT - 1) begin
                            us      <= 20'd0;
                            tx      <= {1'b0, tx[15:1]};
                            bit_cnt <= bit_cnt + 7'd1;
                            ow_low  <= 1'b1;
                            if (bit_cnt == 7'd15) begin
                                bit_cnt <= 7'd0;
                                crc     <= 8'd0;
                                state   <= reading ? S_READ : S_CONV;
                                ow_low  <= reading;
                            end
                        end
                    end

                    S_CONV: if (us == T_CONV_US - 1) begin
                        us      <= 20'd0;
                        reading <= 1'b1;
                        state   <= S_RESET;
                        ow_low  <= 1'b1;
                    end

                    S_READ: begin
                        if (us == T_LOW_1 - 1)  ow_low   <= 1'b0;
                        if (us == T_SAMPLE - 1) read_bit <= ow_in;
                        if (us == T_SLOT - 1) begin
                            us      <= 20'd0;
                            rx      <= {read_bit, rx[71:1]};
                            crc     <= crc_next(crc, read_bit);
                            bit_cnt <= bit_cnt + 7'd1;
                            ow_low  <= 1'b1;
                            if (bit_cnt == 7'd71) begin
                                state  <= S_CHECK;
                                ow_low <= 1'b0;
                            end
                        end
                    end

                    default: state <= S_PAUSE;
                endcase
            end
        end
    end
endmodule
