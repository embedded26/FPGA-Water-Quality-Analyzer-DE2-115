// Turns the three readings into one status.
// A sensor fault takes priority: with a broken sensor the water is never SAFE.
module quality_check #(
    parameter signed [15:0] PH_LOW    = 16'sd650,   // pH 6.50
    parameter signed [15:0] PH_HIGH   = 16'sd850,   // pH 8.50
    parameter signed [15:0] PH_HYST   = 16'sd10,
    parameter signed [15:0] TURB_HIGH = 16'sd50,    // NTU
    parameter signed [15:0] TURB_HYST = 16'sd10,
    parameter signed [15:0] TEMP_LOW  = 16'sd0,     // 0.0 C
    parameter signed [15:0] TEMP_HIGH = 16'sd350,   // 35.0 C
    parameter signed [15:0] TEMP_HYST = 16'sd5
) (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               ph_valid,
    input  wire signed [15:0] ph_x100,
    input  wire               turb_valid,
    input  wire signed [15:0] turb_ntu,
    input  wire               temp_valid,
    input  wire signed [15:0] temp_x10,
    input  wire        [2:0]  fault,      // {temperature, turbidity, pH}
    output wire        [2:0]  alarm,      // {temperature, turbidity, pH}
    output reg         [1:0]  status
);
    localparam WAIT = 2'd0, SAFE = 2'd1, UNSAFE = 2'd2, FAULT = 2'd3;

    reg [2:0] seen;                       // sensors that have reported at least once

    limit_check #(.LOW(PH_LOW), .HIGH(PH_HIGH), .HYST(PH_HYST)) u_ph (
        .clk(clk), .rst_n(rst_n), .clear(fault[0]), .in_valid(ph_valid), .value(ph_x100), .alarm(alarm[0]));

    // Turbidity has no lower limit. The scaled value is never negative.
    limit_check #(.LOW(-16'sd1000), .HIGH(TURB_HIGH), .HYST(TURB_HYST)) u_turb (
        .clk(clk), .rst_n(rst_n), .clear(fault[1]), .in_valid(turb_valid), .value(turb_ntu), .alarm(alarm[1]));

    limit_check #(.LOW(TEMP_LOW), .HIGH(TEMP_HIGH), .HYST(TEMP_HYST)) u_temp (
        .clk(clk), .rst_n(rst_n), .clear(fault[2]), .in_valid(temp_valid), .value(temp_x10), .alarm(alarm[2]));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            seen   <= 3'b000;
            status <= WAIT;
        end else begin
            seen <= seen | {temp_valid, turb_valid, ph_valid};
            if (|fault)          status <= FAULT;
            else if (|alarm)     status <= UNSAFE;
            else if (~&seen)     status <= WAIT;
            else                 status <= SAFE;
        end
    end
endmodule
