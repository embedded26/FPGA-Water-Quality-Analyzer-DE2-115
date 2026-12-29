// Converts 0..9999 to four BCD digits by shift-and-add-3. Takes 14 clocks.
module bin2bcd (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire [13:0] bin,
    output reg         done,
    output wire [15:0] bcd
);
    reg [29:0] sr;
    reg [3:0]  count;
    reg        busy;

    function [3:0] adj(input [3:0] d);
        adj = (d >= 4'd5) ? d + 4'd3 : d;
    endfunction

    wire [29:0] adjusted = {adj(sr[29:26]), adj(sr[25:22]), adj(sr[21:18]), adj(sr[17:14]), sr[13:0]};

    assign bcd = sr[29:14];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sr    <= 30'd0;
            count <= 4'd0;
            busy  <= 1'b0;
            done  <= 1'b0;
        end else begin
            done <= 1'b0;
            if (start && !busy) begin
                sr    <= {16'd0, bin};
                count <= 4'd0;
                busy  <= 1'b1;
            end else if (busy) begin
                sr    <= {adjusted[28:0], 1'b0};
                count <= count + 4'd1;
                if (count == 4'd13) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end
            end
        end
    end
endmodule
