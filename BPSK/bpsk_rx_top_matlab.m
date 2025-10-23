function [frame_valid, payload] = bpsk_rx_top_matlab(rx_signal, fs, fc, sps)
n = 0:length(rx_signal)-1;
lo = cos(2*pi*fc*n/fs);
mixed = rx_signal .* lo;
filt = designfilt('lowpassfir','PassbandFrequency',0.6e6,...
'StopbandFrequency',5e6,'PassbandRipple',0.5,...
'StopbandAttenuation',60,'SampleRate',fs);
lpf_out = filtfilt(filt,double(mixed));
sym_sample = lpf_out(2:sps:end);
rx_bits = sym_sample > 0;
decoded = zeros(1,floor(length(rx_bits)/2));
k = 1;
for i = 1:2:length(rx_bits)-1
    pair = rx_bits(i:i+1);
    if isequal(pair,[1 0])
        decoded(k) = 0;
        k = k + 1;
    elseif isequal(pair,[0 1])
        decoded(k) = 1;
        k = k + 1;
    end
end
decoded = decoded(1:k-1);
frame_valid = 0;
payload = [];
header = [0 1 1 1];
tail = [1 1 1 0];
for i = 1:length(decoded)-31
    frame = decoded(i:i+31);
    if isequal(frame(1:4),header) && isequal(frame(end-3:end),tail)
        payload = frame(5:28);
        frame_valid = 1;
        break
    end
end
end
