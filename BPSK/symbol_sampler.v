module symbol_sampler(
input wire clk,
input wire rst,
input wire sample_strobe,
input wire signed [23:0] filt_in,
output reg signed [23:0] sample_out
);
always @(posedge clk) begin
if(rst) sample_out <= 24'sd0;
else if(sample_strobe) sample_out <= filt_in;
end
endmodule
