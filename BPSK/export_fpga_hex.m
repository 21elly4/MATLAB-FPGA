clc; clear; close all;

if ~exist('bpsk_test_data.mat','file')
    error('bpsk_test_data.mat not found. Run done.m first.');
end
load('bpsk_test_data.mat');

fprintf('Loaded signal: %d samples\n', length(rx_chan));

rom_len = 1024;
n = 0:rom_len-1;
cos_rom = cos(2*pi*n/rom_len);
cos_rom_q = round(cos_rom * (2^11 - 1)); 

fid = fopen('cos_rom.hex', 'w');
for k = 1:length(cos_rom_q)
    val = cos_rom_q(k);
    if val < 0, val = val + 2^12; end  
    fprintf(fid, '%03X\n', val);
end
fclose(fid);
fprintf('cos_rom.hex generated (%d entries, 12-bit)\n', length(cos_rom_q));

rolloff = 0.35;
rrc_span = 12;
rrc = rcosdesign(rolloff, rrc_span, sps, 'sqrt');
fir_q = round(rrc / max(abs(rrc)) * (2^15 - 1));
fid = fopen('fir_coef.hex', 'w');
for k = 1:length(fir_q)
    val = fir_q(k);
    if val < 0, val = val + 2^16; end
    fprintf(fid, '%04X\n', val);
end
fclose(fid);
fprintf('fir_coef.hex generated (%d taps, 16-bit)\n', length(fir_q));

rx = rx_chan(:).';
rx_norm = rx / max(abs(rx));
rx_q = round(rx_norm * (2^11 - 1)); 
fid = fopen('rx_samples_hex.txt', 'w');
for k = 1:length(rx_q)
    val = rx_q(k);
    if val < 0, val = val + 2^12; end
    fprintf(fid, '%03X\n', val);
end
fclose(fid);
fprintf('rx_samples_hex.txt generated (%d samples, 12-bit)\n', length(rx_q));

fprintf('\nAll FPGA input HEX files successfully generated in current folder.\n');