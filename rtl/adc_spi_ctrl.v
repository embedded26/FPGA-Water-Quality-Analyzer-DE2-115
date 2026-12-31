// Reads one single-ended channel of an MCP3208 12-bit ADC over SPI mode 0,0.
//
// One conversion takes 19 SPI clocks:
//   1 start | 2 single-ended | 3-5 channel | 6 sample | 7 null bit | 8-19 data
// DIN changes while SCLK is low. DOUT is captured at the end of the high phase,
// which leaves room for the input synchroniser.
module adc_spi_ctrl #(
    parameter CLK_HZ  = 50_000_000,
    parameter SCLK_HZ = 1_000_000        // MCP3208 limit: 1 MHz at 2.7 V, 2 MHz at 5 V
) (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,            // one-cycle pulse, ignored while busy
    input  wire [2:0]  channel,
    output reg         busy,
    output reg         done,             // one-cycle pulse, data is valid with it
    output reg  [11:0] data,
    output reg         null_ok,          // the ADC sent its null bit, valid with done
    output reg         adc_cs_n,
    output reg         adc_sclk,
    output reg         adc_din,
    input  wire        adc_dout          // already synchronised to clk
);
    // Round up so that SCLK never runs faster than requested.
    localparam HALF = (CLK_HZ + 2 * SCLK_HZ - 1) / (2 * SCLK_HZ);

    localparam S_IDLE = 2'd0, S_SHIFT = 2'd1, S_GAP = 2'd2;

    reg [1:0]  state;
    reg [15:0] timer;
    reg [4:0]  bit_cnt;
    reg [4:0]  cmd;
    reg [12:0] shift;                    // null bit, then data

    wire phase_end = (timer == HALF - 1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            timer    <= 16'd0;
            bit_cnt  <= 5'd0;
            cmd      <= 5'd0;
            shift    <= 13'd0;
            busy     <= 1'b0;
            done     <= 1'b0;
            data     <= 12'd0;
            null_ok  <= 1'b0;
            adc_cs_n <= 1'b1;
            adc_sclk <= 1'b0;
            adc_din  <= 1'b0;
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: if (start) begin
                    state    <= S_SHIFT;
                    busy     <= 1'b1;
                    timer    <= 16'd0;
                    bit_cnt  <= 5'd0;
                    adc_cs_n <= 1'b0;
                    adc_din  <= 1'b1;                    // start bit
                    cmd      <= {1'b1, channel, 1'b0};   // single-ended, D2..D0, don't care
                end

                S_SHIFT: if (!phase_end) begin
                    timer <= timer + 16'd1;
                end else begin
                    timer    <= 16'd0;
                    adc_sclk <= ~adc_sclk;
                    if (adc_sclk) begin                  // end of the high phase
                        shift   <= {shift[11:0], adc_dout};
                        adc_din <= cmd[4];
                        cmd     <= {cmd[3:0], 1'b0};
                        bit_cnt <= bit_cnt + 5'd1;
                        if (bit_cnt == 5'd18) begin
                            state    <= S_GAP;
                            adc_cs_n <= 1'b1;
                            adc_din  <= 1'b0;
                        end
                    end
                end

                // Keep CS high for one SCLK period (at least 500 ns is required).
                S_GAP: if (timer == 2 * HALF - 1) begin
                    state <= S_IDLE;
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    data  <= shift[11:0];
                    null_ok <= ~shift[12];
                end else begin
                    timer <= timer + 16'd1;
                end

                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
