// Two flip-flop synchroniser for a single asynchronous input.
module sync_2ff #(
    parameter RESET_VALUE = 1'b0
) (
    input  wire clk,
    input  wire rst_n,
    input  wire d,
    output reg  q
);
    (* altera_attribute = "-name SYNCHRONIZER_IDENTIFICATION FORCED" *) reg meta;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            meta <= RESET_VALUE;
            q    <= RESET_VALUE;
        end else begin
            meta <= d;
            q    <= meta;
        end
    end
endmodule
