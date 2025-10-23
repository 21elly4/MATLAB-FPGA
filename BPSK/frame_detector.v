module frame_detector(
input wire clk,
input wire rst,
input wire bit_in,
output reg frame_valid,
output reg [11:0] payload_out
);
reg [31:0] shift;
reg [3:0] header;
reg [3:0] tail;
initial begin
header = 4'b0111;
tail = 4'b1110;
end
always @(posedge clk) begin
if(rst) begin
shift <= 32'd0;
payload_out <= 12'd0;
frame_valid <= 1'b0;
end else begin
shift <= {shift[30:0], bit_in};
frame_valid <= 1'b0;
if(shift[31:28] == header && shift[3:0] == tail) begin
payload_out <= shift[27:16];
frame_valid <= 1'b1;
end
end
end
endmodule
