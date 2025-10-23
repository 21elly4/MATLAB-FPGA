module bpsk_rx_top(
input wire clk,
input wire rst,
input wire signed [11:0] adc_in,
output wire [11:0] payload,
output wire payload_valid
);
localparam PHASE_INC = 32'h40000000;
reg [31:0] phase_acc;
wire [9:0] rom_addr;
wire signed [11:0] nco_samp;
wire signed [23:0] mixed;
wire signed [23:0] filt_out;
reg [1:0] sps_cnt;
wire sample_strobe;
wire signed [23:0] sample;
wire bit;
wire [11:0] decoded_data;
wire dec_valid;
nco_rom u_nco(.addr(rom_addr), .dout(nco_samp));
assign rom_addr = phase_acc[31:22];
always @(posedge clk) begin
if(rst) phase_acc <= 32'd0;
else phase_acc <= phase_acc + PHASE_INC;
end
mixer u_mixer(.adc_in(adc_in), .nco(nco_samp), .mixed(mixed));
fir_lpf u_fir(.clk(clk), .rst(rst), .din(mixed), .dout(filt_out));
always @(posedge clk) begin
if(rst) sps_cnt <= 2'd0;
else sps_cnt <= sps_cnt + 2'd1;
end
assign sample_strobe = (sps_cnt == 2'd1);
symbol_sampler u_sampler(.clk(clk), .rst(rst), .sample_strobe(sample_strobe), .filt_in(filt_out), .sample_out(sample));
bit_slicer u_slicer(.clk(clk), .rst(rst), .sample_in(sample), .bit_out(bit));
manchester_decoder u_manch(.clk(clk), .rst(rst), .bit_in(bit), .data_valid(dec_valid), .data_out(decoded_data));
frame_detector u_frame(.clk(clk), .rst(rst), .bit_in(bit), .frame_valid(payload_valid), .payload_out(payload));
endmodule
