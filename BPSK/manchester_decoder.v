module manchester_decoder(
input wire clk,
input wire rst,
input wire bit_in,
output reg data_valid,
output reg [11:0] data_out
);
reg [1:0] window;
reg [5:0] count;
reg [11:0] shiftreg;
always @(posedge clk) begin
if(rst) begin
window <= 2'b00;
count <= 6'd0;
shiftreg <= 12'd0;
data_out <= 12'd0;
data_valid <= 1'b0;
end else begin
window <= {window[0], bit_in};
if(count < 6'd12) begin
if(window == 2'b10) begin
shiftreg <= {shiftreg[10:0], 1'b1};
count <= count + 1;
end else if(window == 2'b01) begin
shiftreg <= {shiftreg[10:0], 1'b0};
count <= count + 1;
end
end
if(count == 6'd12) begin
data_out <= shiftreg;
data_valid <= 1'b1;
count <= 6'd0;
shiftreg <= 12'd0;
end else data_valid <= 1'b0;
end
end
endmodule
