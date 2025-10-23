module nco_rom(
input wire [9:0] addr,
output reg signed [11:0] dout
);
reg signed [11:0] mem [0:1023];
initial $readmemh("cos_rom.hex", mem);
always @(*) begin
dout = mem[addr];
end
endmodule
