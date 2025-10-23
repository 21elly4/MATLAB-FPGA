module fir_lpf(
input wire clk,
input wire rst,
input wire signed [23:0] din,
output reg signed [23:0] dout
);
parameter TAPS = 37;
reg signed [15:0] coef [0:TAPS-1];
initial $readmemh("fir_coef.hex", coef);
reg signed [23:0] delay [0:TAPS-1];
integer i;
always @(posedge clk) begin
if(rst) begin
for(i=0;i<TAPS;i=i+1) delay[i] <= 24'sd0;
dout <= 24'sd0;
end else begin
delay[0] <= din;
for(i=1;i<TAPS;i=i+1) delay[i] <= delay[i-1];
end
end
integer j;
reg signed [47:0] acc;
always @(posedge clk) begin
if(rst) begin
dout <= 24'sd0;
end else begin
acc = 48'sd0;
for(j=0;j<TAPS;j=j+1) acc = acc + (delay[j] * {{8{coef[j][15]}},coef[j]});
dout <= acc >>> 16;
end
end
endmodule
