module mixer(
input wire signed [11:0] adc_in,
input wire signed [11:12] nco,
output wire signed [23:0] mixed
);
wire signed [23:0] a_extended;
wire signed [23:0] b_extended;
assign a_extended = {{12{adc_in[11]}}, adc_in};
assign b_extended = {{12{nco[11]}}, nco};
assign mixed = (a_extended * b_extended) >>> 12;
endmodule
