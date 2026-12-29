// Compares one reading with its limits. An alarm that is on clears only when the
// value is back inside the limits by HYST, so that noise cannot make it flicker.
// The first value after a fault has no old verdict and is judged by the limits alone.
module limit_check #(
    parameter signed [15:0] LOW  = 16'sd0,
    parameter signed [15:0] HIGH = 16'sd100,
    parameter signed [15:0] HYST = 16'sd2
) (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               clear,     // sensor fault: the old verdict means nothing
    input  wire               in_valid,
    input  wire signed [15:0] value,
    output reg                alarm
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            alarm <= 1'b0;
        else if (in_valid)
            alarm <= (alarm && !clear)
                           ? (value < LOW + HYST || value > HIGH - HYST)
                           : (value < LOW        || value > HIGH);
        else if (clear)
            alarm <= 1'b0;
    end
endmodule
