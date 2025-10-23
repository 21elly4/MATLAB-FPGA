module bit_slicer(
input wire clk,
input wire rst,
input wire signed [23:0] sample_in,
output reg bit_out
);
always @(posedge clk) begin
if(rst) bit_out <= 1'b0;
else bit_out <= (sample_in > 24'sd0) ? 1'b1 : 1'b0;
end
endmodule
