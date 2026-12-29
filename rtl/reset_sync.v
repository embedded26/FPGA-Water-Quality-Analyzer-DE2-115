// Asserts reset immediately and releases it in step with the clock.
module reset_sync (
    input  wire clk,
    input  wire arst_n,
    output wire rst_n
);
    reg [1:0] sr;

    always @(posedge clk or negedge arst_n) begin
        if (!arst_n) sr <= 2'b00;
        else         sr <= {sr[0], 1'b1};
    end

    assign rst_n = sr[1];
endmodule
