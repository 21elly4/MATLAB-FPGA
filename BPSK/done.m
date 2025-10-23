clc;
close all;
clear all;

%% ==================== 1. 定义整合参数 ====================
% --- 信号与帧结构参数 ---
data_rate = 20e6;    % 数据速率 R = 20 Mbps
fs        = 60e6;    % 采样率 Fs = 60 MSps
fc        = 15e6;    % 载波频率 fc
sps       = fs / data_rate; % 每比特的采样点数 (SPS = 3)

% --- 帧重复参数 ---
num_frames = 3;      % 要求生成三组帧数据
frame_rate = 2e3;    % 帧数据出现的频率为 2kHz

% --- 新增: 可配置的前导零 ---
preamble_bits_count = 102400; % 设置第一帧数据出现前的前导零数量

% --- 帧结构 ---
frame_header = [0, 1, 1, 1]; % 数据头 "0111"
frame_tail   = [1, 1, 1, 0]; % 数据尾 "1110"
test_data    = [1, 0, 1, 0, 1, 1, 0, 0, 1, 0, 1, 0]; % 12bit原始数据

% --- 硬件仿真参数 ---
rom_size     = 1024; % Cosine ROM 的大小
dac_bits     = 12;   % DAC的位宽
Ac           = 1024; % 幅度 
phase_acc_bits = 32; % DDS 相位累加器的位宽

% --- 信道与测试偏差参数 ---
snr_db       = 10;        % AWGN 信噪比 (dB)
cfo_hz       = 200e3;     % 载波频偏 (Hz)，用于测试 Costas 性能
phi0_rad     = pi/6;      % 初始相位偏移 (rad)

fprintf('BPSK 调制器参数 (带可配置前导零)\n');
fprintf('数据速率: %.2f Mbps, 采样率: %.2f MSps, SPS: %d\n', data_rate/1e6, fs/1e6, sps);
fprintf('载波频率: %.2f MHz\n', fc/1e6);
fprintf('生成帧数: %d, 帧率: %.1f kHz\n', num_frames, frame_rate/1e3);

%% ==================== 2. 生成基带信号 (添加前导) ====================
% 2.1 构造单帧的比特流 (32 bit)
manchester_encoded = zeros(1, length(test_data) * 2);
manchester_encoded(1:2:end) = test_data;
manchester_encoded(2:2:end) = 1 - test_data;
single_frame_bits = [frame_header, manchester_encoded, frame_tail];

% 2.2 将单帧比特流转换为基带信号电平
levels = 2 * single_frame_bits - 1; % 0→-1, 1→+1
single_frame_baseband = repelem(levels, sps); % 32 bits * 3 sps = 96 samples

% 2.3 根据帧率计算补零长度
total_samples_per_frame = fs / frame_rate; % 60e6 / 2e3 = 30000 samples
data_samples_per_frame = length(single_frame_baseband); % 96 samples
padding_samples = total_samples_per_frame - data_samples_per_frame; % 30000 - 96 = 29904 samples

fprintf('每帧周期总样本数: %d\n', total_samples_per_frame);
fprintf('其中数据样本数: %d, 补零样本数: %d\n', data_samples_per_frame, padding_samples);

% 2.4 创建补零部分的基带信号
padding_baseband = -1 * ones(1, padding_samples);

% 2.5 组合成一个"数据+补零"的基本模式
single_pattern_baseband = [single_frame_baseband, padding_baseband];

% 2.6 重复这个基本模式 num_frames 次，形成所有帧的信号部分
all_frames_signal = repmat(single_pattern_baseband, 1, num_frames);

% 2.7 根据 preamble_bits_count 创建前导零信号
preamble_samples = preamble_bits_count * sps;
preamble_baseband = -1 * ones(1, preamble_samples);
fprintf('添加了 %d 个前导零 (%d 个采样点)\n', preamble_bits_count, preamble_samples);

% 2.8 将前导信号和帧信号拼接成最终的基带信号
baseband_signal = [preamble_baseband, all_frames_signal];


%% ==================== 3. 准备载波ROM  ====================
c_index = 0:(rom_size-1);
c_rom = round(Ac * cos(2 * pi * c_index / rom_size));


%% ==================== 4. DDS + BPSK 调制  ====================
% 4.1 计算DDS频率控制字
freq_word = round(fc * (2^phase_acc_bits) / fs);

% 4.2 初始化
signal_len = length(baseband_signal);
dac_o = zeros(1, signal_len);
phase_acc     = 0; 

% 4.3 逐个采样点进行调制
for i = 1:signal_len
    rom_addr = bitshift(phase_acc, -(phase_acc_bits - log2(rom_size))) + 1;
    carrier_sample = c_rom(rom_addr);
    
    dac_o(i) = baseband_signal(i) * carrier_sample;
    
    phase_acc = mod(phase_acc + freq_word, 2^phase_acc_bits);
end

%% ==================== 5. 绘图显示结果  ====================
figure('Position', [100 100 1200 600]);

% 绘制完整的调制后信号
plot(dac_o);
hold on; % 保持当前图像，以便添加标记

% 循环标记每一帧的起始位置
for k = 1:num_frames
    % 计算第 k 帧的起始采样点索引 
    start_index = preamble_samples + (k - 1) * total_samples_per_frame + 1;
    
    % 在起始位置绘制一条红色的垂直虚线
    xline(start_index, '--r', 'LineWidth', 2);
    
    % 在垂直线上方添加文本标签
    text(start_index, Ac * 1.1, ['  帧 ' num2str(k) ' 开始'], 'Color', 'red', 'FontSize', 10);
end

hold off;

% 添加标题和坐标轴标签
title(sprintf('带 %d 前导零的 BPSK 信号 (共 %d 帧, 帧率 %.1f kHz)', preamble_bits_count, num_frames, frame_rate/1e3));
xlabel('采样点 (Sample Index)');
ylabel('幅度 (DAC值)');
grid on;

% 调整Y轴范围，为文本标签留出空间
ylim([-Ac*1.2, Ac*1.2]);

%% ==================== 5+. 加入信道与偏差（AWGN + 载波频偏 + 相位偏移） ====================
% 使用名义 fc 基础上注入 CFO 与相位偏移，以模拟"实际接收频率 = fc + cfo_hz，且有相位偏移"
n = 0:(signal_len-1);
rx_carrier_imp = Ac * cos(2*pi*(fc + cfo_hz) * n / fs + phi0_rad);
rx_noiseless = baseband_signal .* rx_carrier_imp;

% 加性高斯白噪声（按 SNR_dB 注入）
sig_pow = mean(rx_noiseless.^2);
noise_pow = sig_pow / (10^(snr_db/10));
noise_std = sqrt(noise_pow);
noise = noise_std * randn(1, signal_len);
rx_chan = rx_noiseless + noise;

% 供对比绘图（可选）
figure('Position', [120 120 1200 400]);
% plot(rx_chan(1:min(5000, signal_len)));
plot(rx_chan);

grid on; title(sprintf('含信道与偏差的接收信号 | SNR=%.1f dB, CFO=%.1f kHz, \nc0=%.2f rad', snr_db, cfo_hz/1e3, phi0_rad));
xlabel('样本'); ylabel('幅度');

save('bpsk_test_data.mat', 'rx_chan', 'test_data', 'fs', 'fc', 'sps');

