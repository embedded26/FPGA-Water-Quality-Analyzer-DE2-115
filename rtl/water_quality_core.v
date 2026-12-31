// Complete water quality monitor, apart from board pins and synchronisers.
//
// The default calibration assumes that each analog sensor output (0-5 V) passes
// a 2:3 divider into an MCP3208 with a 3.3 V reference:
//   counts = V_sensor * (2/3) / 3.3 * 4096 = V_sensor * 827.5
// See docs/calibration.md for how to work out these numbers for a real sensor.
module water_quality_core #(
    parameter CLK_HZ     = 50_000_000,
    parameter SCLK_HZ    = 1_000_000,
    parameter SAMPLE_HZ  = 1024,         // conversions per second, shared by two channels
    parameter LOG2_AVG   = 8,            // 256 samples per reading: two readings a second
    parameter T_CONV_US  = 750_000,
    parameter T_PAUSE_US = 250_000,
    parameter T_POWER_US = 50_000,

    // pH x 100 = 700 + (2.5 V - V) / 0.18 V * 100
    parameter signed [47:0] PH_B = -48'sd44000,
    parameter signed [47:0] PH_C = 48'sd136897422,

    // NTU = -1120.4 V^2 + 5742.3 V - 4352.9, valid from 2.56 V upwards
    parameter signed [47:0] TURB_A     = -48'sd27453,
    parameter signed [47:0] TURB_B     = 48'sd116426281,
    parameter signed [47:0] TURB_C     = -48'sd73029543526,
    parameter        [11:0] TURB_X_MIN = 12'd2120
) (
    input  wire        clk,
    input  wire        rst_n,
    // MCP3208: channel 0 is pH, channel 1 is turbidity
    output wire        adc_cs_n,
    output wire        adc_sclk,
    output wire        adc_din,
    input  wire        adc_dout,
    // DS18B20
    input  wire        ow_in,
    output wire        ow_low,
    // Displays
    output wire [55:0] hex_n,
    output wire [7:0]  lcd_data,
    output wire        lcd_rs,
    output wire        lcd_rw,
    output wire        lcd_en,
    // Status: 0 wait, 1 safe, 2 unsafe, 3 sensor fault
    output wire [1:0]  status,
    output wire [2:0]  alarm,            // {temperature, turbidity, pH}
    output reg  [2:0]  fault             // {temperature, turbidity, pH}
);
    // A sample this close to either end means a broken wire or a short. Every sample counts: a loose wire
    // that is open for a moment only shifts the average, which can turn unsafe water into a safe reading.
    localparam [11:0] RAW_LOW = 12'd8, RAW_HIGH = 12'd4087;
    localparam SAMPLE_CLKS = CLK_HZ / SAMPLE_HZ;

    // ---- ADC: the two channels take turns -----------------------------------
    reg  [31:0] sample_timer;
    reg         adc_start;
    reg         channel;
    wire        adc_done;
    wire [11:0] adc_data;
    wire        adc_null_ok;
    wire        sample_ok = adc_null_ok && (adc_data > RAW_LOW) && (adc_data < RAW_HIGH);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_timer <= 32'd0;
            adc_start    <= 1'b0;
            channel      <= 1'b0;
        end else begin
            adc_start <= 1'b0;
            if (sample_timer == SAMPLE_CLKS - 1) begin
                sample_timer <= 32'd0;
                adc_start    <= 1'b1;
            end else begin
                sample_timer <= sample_timer + 32'd1;
            end
            if (adc_done) channel <= ~channel;
        end
    end

    adc_spi_ctrl #(.CLK_HZ(CLK_HZ), .SCLK_HZ(SCLK_HZ)) u_adc (
        .clk(clk), .rst_n(rst_n), .start(adc_start), .channel({2'b00, channel}),
        /* verilator lint_off PINCONNECTEMPTY */
        .busy(),
        /* verilator lint_on PINCONNECTEMPTY */
        .done(adc_done), .data(adc_data), .null_ok(adc_null_ok),
        .adc_cs_n(adc_cs_n), .adc_sclk(adc_sclk), .adc_din(adc_din), .adc_dout(adc_dout));

    wire        ph_avg_valid, turb_avg_valid;
    wire [11:0] ph_avg, turb_avg;
    wire        ph_raw_ok, turb_raw_ok;

    avg_filter #(.WIDTH(12), .LOG2_N(LOG2_AVG)) u_ph_avg (
        .clk(clk), .rst_n(rst_n), .in_valid(adc_done && !channel), .in_data(adc_data), .in_ok(sample_ok),
        .out_valid(ph_avg_valid), .out_data(ph_avg), .out_ok(ph_raw_ok));

    avg_filter #(.WIDTH(12), .LOG2_N(LOG2_AVG)) u_turb_avg (
        .clk(clk), .rst_n(rst_n), .in_valid(adc_done && channel), .in_data(adc_data), .in_ok(sample_ok),
        .out_valid(turb_avg_valid), .out_data(turb_avg), .out_ok(turb_raw_ok));

    // ---- Engineering units --------------------------------------------------
    wire               ph_valid, turb_valid, temp_valid, temp_error;
    wire signed [15:0] ph_x100, turb_ntu, temp_x10;

    scale_calib #(.A(48'sd0), .B(PH_B), .C(PH_C), .SHIFT(16),
                  .Y_MIN(16'sd0), .Y_MAX(16'sd1400)) u_ph_scale (
        .clk(clk), .rst_n(rst_n), .in_valid(ph_avg_valid && ph_raw_ok), .x(ph_avg),
        .out_valid(ph_valid), .y(ph_x100));

    scale_calib #(.A(TURB_A), .B(TURB_B), .C(TURB_C), .SHIFT(24), .X_MIN(TURB_X_MIN),
                  .Y_MIN(16'sd0), .Y_MAX(16'sd3000)) u_turb_scale (
        .clk(clk), .rst_n(rst_n), .in_valid(turb_avg_valid && turb_raw_ok), .x(turb_avg),
        .out_valid(turb_valid), .y(turb_ntu));

    temp_if #(.CLK_HZ(CLK_HZ), .T_CONV_US(T_CONV_US), .T_PAUSE_US(T_PAUSE_US)) u_temp (
        .clk(clk), .rst_n(rst_n), .ow_in(ow_in), .ow_low(ow_low),
        .valid(temp_valid), .error(temp_error), .temp_x10(temp_x10));

    // ---- Faults and status --------------------------------------------------
    // A fault clears only when the same sensor gives a good reading again.
    reg [2:0] seen;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            fault <= 3'b000;
            seen  <= 3'b000;
        end else begin
            seen <= seen | {temp_valid, turb_valid, ph_valid};

            if (ph_avg_valid && !ph_raw_ok)     fault[0] <= 1'b1;
            else if (ph_valid)                  fault[0] <= 1'b0;

            if (turb_avg_valid && !turb_raw_ok) fault[1] <= 1'b1;
            else if (turb_valid)                fault[1] <= 1'b0;

            if (temp_error)                     fault[2] <= 1'b1;
            else if (temp_valid)                fault[2] <= 1'b0;
        end
    end

    quality_check u_quality (
        .clk(clk), .rst_n(rst_n),
        .ph_valid(ph_valid),     .ph_x100(ph_x100),
        .turb_valid(turb_valid), .turb_ntu(turb_ntu),
        .temp_valid(temp_valid), .temp_x10(temp_x10),
        .fault(fault), .alarm(alarm), .status(status));

    display_ctrl #(.CLK_HZ(CLK_HZ), .T_POWER_US(T_POWER_US)) u_display (
        .clk(clk), .rst_n(rst_n),
        .ph_x100(ph_x100), .turb_ntu(turb_ntu), .temp_x10(temp_x10),
        .show(seen & ~fault), .status(status), .hex_n(hex_n),
        .lcd_data(lcd_data), .lcd_rs(lcd_rs), .lcd_rw(lcd_rw), .lcd_en(lcd_en));
endmodule
