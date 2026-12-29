// Terasic DE2-115 board top level.
//   GPIO[0] ADC CS_n   GPIO[1] ADC SCLK   GPIO[2] ADC DIN   GPIO[3] ADC DOUT
//   GPIO[4] DS18B20 data, with a 4.7 kohm pull-up to 3.3 V
//
// The parameters exist so that simulation can shorten the long waits.
module de2_115_top #(
    parameter CLK_HZ     = 50_000_000,
    parameter SAMPLE_HZ  = 1024,
    parameter LOG2_AVG   = 8,
    parameter T_CONV_US  = 750_000,
    parameter T_PAUSE_US = 250_000,
    parameter T_POWER_US = 50_000
) (
    input  wire       CLOCK_50,
    input  wire       KEY0_N,            // reset while pressed
    output wire       ADC_CS_N,
    output wire       ADC_SCLK,
    output wire       ADC_DIN,
    input  wire       ADC_DOUT,
    inout  wire       OW_DQ,
    output wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5, HEX6, HEX7,
    output wire [7:0] LCD_DATA,
    output wire       LCD_RS,
    output wire       LCD_RW,
    output wire       LCD_EN,
    output wire       LCD_ON,
    output wire       LCD_BLON,
    output wire       LEDG_SAFE,
    output wire       LEDR_UNSAFE,
    output wire [2:0] LEDR_ALARM,        // {temperature, turbidity, pH} outside its limits
    output wire [2:0] LEDR_FAULT         // {temperature, turbidity, pH} sensor fault
);
    wire       rst_n, adc_dout_s, ow_in_s, ow_low;
    wire [1:0] status;

    reset_sync u_rst (.clk(CLOCK_50), .arst_n(KEY0_N), .rst_n(rst_n));

    // An unplugged ADC reads as all ones and an idle 1-Wire bus is high.
    sync_2ff #(.RESET_VALUE(1'b1)) u_sync_adc (.clk(CLOCK_50), .rst_n(rst_n), .d(ADC_DOUT), .q(adc_dout_s));
    sync_2ff #(.RESET_VALUE(1'b1)) u_sync_ow  (.clk(CLOCK_50), .rst_n(rst_n), .d(OW_DQ),    .q(ow_in_s));

    assign OW_DQ = ow_low ? 1'b0 : 1'bz;

    water_quality_core #(
        .CLK_HZ(CLK_HZ), .SAMPLE_HZ(SAMPLE_HZ), .LOG2_AVG(LOG2_AVG),
        .T_CONV_US(T_CONV_US), .T_PAUSE_US(T_PAUSE_US), .T_POWER_US(T_POWER_US)
    ) u_core (
        .clk(CLOCK_50), .rst_n(rst_n),
        .adc_cs_n(ADC_CS_N), .adc_sclk(ADC_SCLK), .adc_din(ADC_DIN), .adc_dout(adc_dout_s),
        .ow_in(ow_in_s), .ow_low(ow_low),
        .hex_n({HEX7, HEX6, HEX5, HEX4, HEX3, HEX2, HEX1, HEX0}),
        .lcd_data(LCD_DATA), .lcd_rs(LCD_RS), .lcd_rw(LCD_RW), .lcd_en(LCD_EN),
        .status(status), .alarm(LEDR_ALARM), .fault(LEDR_FAULT));

    assign LCD_ON      = 1'b1;
    assign LCD_BLON    = 1'b1;
    assign LEDG_SAFE   = (status == 2'd1);
    assign LEDR_UNSAFE = (status == 2'd2);
endmodule
