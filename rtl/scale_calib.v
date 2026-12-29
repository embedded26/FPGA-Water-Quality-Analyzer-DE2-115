// Converts an averaged ADC reading to engineering units with a quadratic:
//   y = round((A*x*x + B*x + C) / 2**SHIFT), limited to Y_MIN..Y_MAX
// x is first limited to at least X_MIN, for sensors whose curve is only valid
// above a given voltage. Set A to 0 for a straight line.
// Latency: 5 clocks.
module scale_calib #(
    parameter signed [47:0] A     = 48'sd0,
    parameter signed [47:0] B     = 48'sd65536,
    parameter signed [47:0] C     = 48'sd0,
    parameter               SHIFT = 16,
    parameter        [11:0] X_MIN = 12'd0,
    parameter signed [15:0] Y_MIN = 16'sd0,
    parameter signed [15:0] Y_MAX = 16'sd4095
) (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               in_valid,
    input  wire        [11:0] x,
    output reg                out_valid,
    output reg  signed [15:0] y
);
    localparam signed [47:0] HALF_LSB = 48'sd1 <<< (SHIFT - 1);
    localparam signed [47:0] Y_MIN_W  = {{32{Y_MIN[15]}}, Y_MIN};
    localparam signed [47:0] Y_MAX_W  = {{32{Y_MAX[15]}}, Y_MAX};

    reg        [3:0]  valid;
    reg signed [12:0] x1, x2;
    reg signed [25:0] xx2;
    reg signed [47:0] ax3, bx3, y4;
    wire signed [47:0] sum = ax3 + bx3 + C + HALF_LSB;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid     <= 4'd0;
            out_valid <= 1'b0;
            x1        <= 13'sd0;
            x2        <= 13'sd0;
            xx2       <= 26'sd0;
            ax3       <= 48'sd0;
            bx3       <= 48'sd0;
            y4        <= 48'sd0;
            y         <= 16'sd0;
        end else begin
            valid     <= {valid[2:0], in_valid};
            out_valid <= valid[3];

            x1  <= (x < X_MIN) ? {1'b0, X_MIN} : {1'b0, x};
            x2  <= x1;
            xx2 <= x1 * x1;
            ax3 <= A * xx2;
            bx3 <= B * x2;
            y4  <= sum >>> SHIFT;

            if (y4 < Y_MIN_W)      y <= Y_MIN;
            else if (y4 > Y_MAX_W) y <= Y_MAX;
            else                   y <= y4[15:0];
        end
    end
endmodule
