// Averages 2**LOG2_N samples, with rounding, and then starts again.
module avg_filter #(
    parameter WIDTH  = 12,
    parameter LOG2_N = 4
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             in_valid,
    input  wire [WIDTH-1:0] in_data,
    output reg              out_valid,
    output reg  [WIDTH-1:0] out_data
);
    localparam SUM_W = WIDTH + LOG2_N;
    localparam [SUM_W:0] ROUND = 1 << (LOG2_N - 1);

    reg  [SUM_W-1:0]  sum;
    reg  [LOG2_N-1:0] count;
    wire [SUM_W:0]    total   = {1'b0, sum} + {{(LOG2_N + 1){1'b0}}, in_data};
    wire [SUM_W:0]    rounded = total + ROUND;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sum       <= {SUM_W{1'b0}};
            count     <= {LOG2_N{1'b0}};
            out_valid <= 1'b0;
            out_data  <= {WIDTH{1'b0}};
        end else begin
            out_valid <= 1'b0;
            if (in_valid) begin
                count <= count + 1'b1;
                if (&count) begin
                    sum       <= {SUM_W{1'b0}};
                    out_valid <= 1'b1;
                    // Rounding up a full-scale input must not wrap to zero.
                    out_data  <= rounded[SUM_W] ? {WIDTH{1'b1}} : rounded[SUM_W-1:LOG2_N];
                end else begin
                    sum <= total[SUM_W-1:0];
                end
            end
        end
    end
endmodule
