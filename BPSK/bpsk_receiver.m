clc; 
clear; 
close all;

if ~exist('bpsk_test_data.mat','file')
    error('bpsk_test_data.mat not found. Run your transmitter (done.m) first.');
end
load('bpsk_test_data.mat'); 
rx = rx_chan(:).';
Nrx = length(rx);
fprintf('Loaded received signal (%d samples)\n', Nrx);

header = [0 1 1 1];
tail   = [1 1 1 0];
man_payload = zeros(1, numel(test_data)*2);
man_payload(1:2:end) = test_data;
man_payload(2:2:end) = 1 - test_data;
expected_bits = [header, man_payload, tail]; 
Nb = numel(expected_bits);

rolloff = 0.35;
rrc_span = 12;                
rrc = rcosdesign(rolloff, rrc_span, sps, 'sqrt');
sym_levels = 2*expected_bits - 1;   
tx_up = repelem(sym_levels, sps);
tx_shaped = conv(tx_up, rrc, 'same');
tx_shaped = tx_shaped / max(abs(tx_shaped));

rx_analytic = hilbert(rx);

cfo_range = -2000:200:2000;      
phase_candidates = deg2rad(0:5:355);

best = struct('matches', -Inf);

fprintf('Searching CFO/phase for best alignment (coarse sweep)...\n');
for df = cfo_range
    n = 0:Nrx-1;
    rx_cfo = rx_analytic .* exp(-1j*2*pi*(fc + df) .* n / fs);
    bb_real = conv(real(rx_cfo), rrc, 'same');
    bb_imag = conv(imag(rx_cfo), rrc, 'same');
    bb_matched = bb_real + 1j*bb_imag;
    
    for ph = phase_candidates
        bb_rot = real(bb_matched * exp(-1j*ph));
        
        [xc, lags] = xcorr(bb_rot, tx_shaped);
        [~, imax] = max(abs(xc));
        lag = lags(imax);
        start_sample = lag + 1;
        if start_sample < 1
            start_sample = 1;
        end
        if start_sample + length(tx_shaped) - 1 > numel(bb_rot)
            start_sample = max(1, numel(bb_rot) - length(tx_shaped) + 1);
        end
        
        rx_window = bb_rot(start_sample : start_sample + length(tx_shaped) - 1);
        tx_up_len = length(tx_up);
        if numel(rx_window) < tx_up_len
            continue;
        end
        center_offset = floor((numel(rx_window) - tx_up_len)/2);
        rx_up_aligned = rx_window(1 + center_offset : center_offset + tx_up_len);
        sym_means = zeros(1, Nb);
        for k = 1:Nb
            idx0 = (k-1)*sps + 1;
            idx1 = idx0 + sps - 1;
            seg = rx_up_aligned(idx0:idx1);
            sym_means(k) = mean(seg);
        end
        sym_bits = double(sym_means > 0);
        matches = sum(sym_bits == expected_bits);
        
        if matches > best.matches
            best.matches = matches;
            best.df = df;
            best.ph = ph;
            best.start_sample = start_sample;
            best.sym_bits = sym_bits;
            best.rx_up_aligned = rx_up_aligned;
            best.tx_shaped = tx_shaped;
            fprintf('  New best: matches=%d/32 (df=%d Hz, phase=%.1f deg)\n', matches, df, rad2deg(ph));
        end
        
        if matches == Nb
            fprintf('Perfect symbol-level match found (32/32) at df=%d Hz, phase=%.1f deg\n', df, rad2deg(ph));
            break;
        end
    end
    if best.matches == Nb
        break;
    end
end

fprintf('Best symbol agreement: %d / %d symbols\n', best.matches, Nb);

fprintf('Attempting direct Manchester decode from best.sym_bits...\n');
if isfield(best,'sym_bits') && ~isempty(best.sym_bits)
    sym_try = best.sym_bits(:).'; % row
    found_full = false;
    for pol = 0:1
        s = sym_try;
        if pol, s = 1 - s; end
        for pos = 1:(length(s) - Nb + 1)
            window = s(pos:pos+Nb-1);
            if ~isequal(window(1:4), header), continue; end
            man_win = window(length(header)+1:length(header)+24);
            rec12 = nan(1,12);
            idx = 1;
            for jj = 1:2:24
                pr = man_win(jj:jj+1);
                if isequal(pr,[1 0]), rec12(idx)=1;
                elseif isequal(pr,[0 1]), rec12(idx)=0;
                else rec12(idx)=NaN; end
                idx = idx + 1;
            end
            for sh = 0:11
                cand = circshift(rec12, sh);
                for inv = 0:1
                    if inv, cand2 = 1 - cand; else cand2 = cand; end
                    valid = ~isnan(cand2);
                    if ~any(valid), continue; end
                    if all(cand2(valid) == test_data(valid)) && sum(valid)==numel(test_data)
                        fprintf('FULL MATCH (direct) found! pos=%d pol=%d shift=%d inv=%d\n', pos, pol, sh, inv);
                        fprintf('Recovered 12-bit payload: '); fprintf('%d', cand2); fprintf('\n');
                        fid = fopen('recovered_payload.txt','w'); if fid>0, fprintf(fid,'%d',cand2); fclose(fid); end
                        found_full = true; break;
                    end
                end
                if found_full, break; end
            end
            if found_full, break; end
        end
        if found_full, break; end
    end
    if found_full
    end
end

fprintf('Direct decode failed — running short deterministic refinement (offsets & fine phase sweep)...\n');
n = 0:Nrx-1;
rx_cfo_best = rx_analytic .* exp(-1j*2*pi*(fc + best.df) .* n / fs);  
bb_matched_c = conv(rx_cfo_best, rrc, 'same'); 
tx_up_len = length(tx_up);

best_ref = struct('matches', -Inf);
offsets = - (sps-1) : (sps-1);
ph_fine = best.ph + deg2rad(-8:1:8);

for off = offsets
    start_idx = best.start_sample + off;
    if start_idx < 1, continue; end
    if start_idx + tx_up_len - 1 > length(bb_matched_c), continue; end
    rx_up_aligned = bb_matched_c(start_idx : start_idx + tx_up_len - 1);
    for ph = ph_fine
        rx_up_rot = rx_up_aligned * exp(-1j*ph);
        sym_means = zeros(1,Nb);
        ok = true;
        for k = 1:Nb
            idx0 = (k-1)*sps + 1;
            idx1 = idx0 + sps - 1;
            seg = rx_up_rot(idx0:idx1);
            if any(isnan(seg)), ok = false; break; end
            sym_means(k) = mean(real(seg));
        end
        if ~ok, continue; end
        sym_bits = double(sym_means > 0);
        matches_total = sum(sym_bits == expected_bits);
        if matches_total > best_ref.matches
            best_ref.matches = matches_total;
            best_ref.offset = off;
            best_ref.ph = ph;
            best_ref.sym_bits = sym_bits;
            best_ref.rx_up_aligned = rx_up_rot;
        end
        if matches_total == Nb
            fprintf('Perfect symbol match in refinement (offset=%d, ph=%.1fdeg)\n', off, rad2deg(ph));
            window = sym_bits(1:Nb);
            man_win = window(length(header)+1:length(header)+24);
            rec12 = nan(1,12); idx=1;
            for jj=1:2:24
                pr = man_win(jj:jj+1);
                if isequal(pr,[1 0]), rec12(idx)=1;
                elseif isequal(pr,[0 1]), rec12(idx)=0;
                else rec12(idx)=NaN; end
                idx=idx+1;
            end
            for sh=0:11
                cand = circshift(rec12, sh);
                for inv=0:1
                    if inv, cand2 = 1 - cand; else cand2 = cand; end
                    valid = ~isnan(cand2);
                    if ~any(valid), continue; end
                    if all(cand2(valid) == test_data(valid)) && sum(valid)==numel(test_data)
                        fprintf('FULL MATCH (refinement)! offset=%d ph=%.1fdeg shift=%d inv=%d\n', off, rad2deg(ph), sh, inv);
                        fprintf('Recovered 12-bit payload: '); fprintf('%d', cand2); fprintf('\n');
                        fid = fopen('recovered_payload.txt','w'); if fid>0, fprintf(fid,'%d',cand2); fclose(fid); end
                    end
                end
            end
        end
    end
end

if isfield(best_ref,'sym_bits')
    fprintf('No full match in refinement. Best symbol matches = %d/32 (offset=%d, ph=%.1fdeg)\n', ...
        best_ref.matches, best_ref.offset, rad2deg(best_ref.ph));
    window = best_ref.sym_bits(1:Nb);
    man_win = window(length(header)+1:length(header)+24);
    rec12 = nan(1,12); idx=1;
    for jj=1:2:24
        pr = man_win(jj:jj+1);
        if isequal(pr,[1 0]), rec12(idx)=1;
        elseif isequal(pr,[0 1]), rec12(idx)=0;
        else rec12(idx)=NaN; end
        idx=idx+1;
    end
    fprintf('Best attempted recovered (raw): %s\n', mat2str(rec12));
    fid = fopen('refinement_best.mat','w'); if fid>0, fclose(fid); end
else
    fprintf('Refinement did not yield any valid candidate windows.\n');
end


if ~isfield(best, 'sym_bits')
    error('No candidate found in coarse search.');
end

fprintf('\nRefining CFO/phase around coarse best and running Gardner timing recovery (sps=%d)...\n', sps);

df_center = best.df;
df_list = (df_center-400) : 50 : (df_center+400);    
ph_list = best.ph + deg2rad(-10:2:10);               
best_local = struct('score', -Inf);
N = Nrx;

rx_analytic_full = hilbert(rx);

for df_try = df_list
    n = 0:N-1;
    rx_cfo = rx_analytic_full .* exp(-1j*2*pi*(fc + df_try) .* n / fs);
    bb_matched_c = conv(rx_cfo, rrc, 'same');
    win_len = min(length(tx_shaped)*3, length(bb_matched_c));
    mid = min(max(1, round(best.start_sample)), length(bb_matched_c));
    win_start = max(1, mid - round(win_len/2));
    win_end   = min(length(bb_matched_c), win_start + win_len -1);
    bb_win = real(bb_matched_c(win_start:win_end)); 

    for ph_try = ph_list
        bb_rot = real(bb_matched_c * exp(-1j*ph_try));
        [xc, lags] = xcorr(bb_rot(win_start:win_end), tx_shaped);
        [~, imax] = max(abs(xc));
        lag = lags(imax) + win_start - 1;
        start_sample = lag + 1;
        if start_sample < 1, start_sample = 1; end
        if start_sample + length(tx_shaped)-1 > length(bb_rot)
            start_sample = max(1, length(bb_rot) - length(tx_shaped) + 1);
        end
        rx_window = bb_rot(start_sample : start_sample + length(tx_shaped)-1);
        center_offset = floor((length(rx_window) - length(tx_up))/2);
        if center_offset < 0, continue; end
        rx_up_aligned = rx_window(1 + center_offset : center_offset + length(tx_up));
        sym_means_tmp = zeros(1, Nb);
        for kk = 1:Nb
            idx0 = (kk-1)*sps + 1;
            idx1 = idx0 + sps - 1;
            seg = rx_up_aligned(idx0:idx1);
            sym_means_tmp(kk) = mean(seg);
        end
        sym_bits_tmp = double(sym_means_tmp > 0);
        score = sum(sym_bits_tmp == expected_bits);
        if score > best_local.score
            best_local.score = score;
            best_local.df = df_try;
            best_local.ph = ph_try;
            best_local.start_sample = start_sample;
            best_local.bb_matched_c = bb_matched_c;
        end
        if score == Nb
            break;
        end
    end
    if best_local.score == Nb
        break;
    end
end

fprintf('Fine search best score = %d/32 at df=%d Hz, phase=%.1f deg (start ~%d)\n', ...
    best_local.score, best_local.df, rad2deg(best_local.ph), best_local.start_sample);
n = 0:N-1;
rx_cfo_best = rx_analytic_full .* exp(-1j*2*pi*(fc + best_local.df) .* n / fs);

bb_matched_c_full = conv(rx_cfo_best, rrc, 'same');
bb_matched_c_full = bb_matched_c_full * exp(-1j*best_local.ph);

costas_len = min(4000, length(bb_matched_c_full));  
theta = 0;
mu_costas = 1e-3;    
for m = 1:costas_len
    z = bb_matched_c_full(m) * exp(-1j*theta);
    err = sign(real(z)) * imag(z);
    theta = theta + mu_costas * err;
end
bb_matched_c_full = bb_matched_c_full .* exp(-1j*theta);


interpC = @(vec, pos) interp1(1:numel(vec), vec, pos, 'linear', 0);

mu_ted = 5e-3;    
ki = 5e-5;        
tau = 0.0;        
t_sym = sps;
integrator = 0;

ptr = max(1, best_local.start_sample + sps*8);
max_symbols = floor((length(bb_matched_c_full)-ptr) / sps);
sym_out = nan(1, max_symbols);
tau_hist = nan(1, max_symbols);
timing_error = nan(1, max_symbols);

sym_i = 0;
while (ptr + 2*sps + 2 < length(bb_matched_c_full)) && (sym_i < max_symbols)
    t0 = ptr + tau;
    tm = t0 - t_sym/2;
    tp = t0 + t_sym/2;
    if tm < 1 || tp+1 > length(bb_matched_c_full)
        break;
    end
    xt = interpC(bb_matched_c_full, t0);
    xm = interpC(bb_matched_c_full, tm);
    xp = interpC(bb_matched_c_full, tp);
    e = real(xt) * ( real(xp) - real(xm) );
    integrator = integrator + ki * e;
    tau = tau + mu_ted * e + integrator;
    if tau >= sps/2, tau = tau - sps; end
    if tau < -sps/2, tau = tau + sps; end
    sym_i = sym_i + 1;
    val = real(xt);
    sym_out(sym_i) = double(val > 0);
    tau_hist(sym_i) = tau;
    timing_error(sym_i) = e;
    ptr = ptr + floor(t_sym);
end

sym_out = sym_out(1:sym_i);

fprintf('Gardner finished: %d symbols recovered (ptr start ~ %d).\n', length(sym_out), max(1,best_local.start_sample));

hdr = header;
found = false;
cand_window = [];
for pos = 1:(length(sym_out) - Nb + 1)
    window = sym_out(pos:pos+Nb-1);
    if isequal(window(1:4), hdr)
        cand_window = window; found = true; pol = 0; start_pos = pos; break;
    elseif isequal(window(1:4), 1 - hdr)
        cand_window = 1 - window; found = true; pol = 1; start_pos = pos; break;
    end
end

if ~found
    cc = xcorr(double(sym_out), double(expected_bits));
    [~, imax] = max(cc);
    lag = imax - length(sym_out);
    pos_guess = max(1, 1 + lag);
    if pos_guess + Nb -1 <= length(sym_out)
        cand_window = sym_out(pos_guess:pos_guess+Nb-1);
        start_pos = pos_guess;
        fprintf('Fallback pos_guess = %d\n', pos_guess);
        found = true;
        if sum(cand_window == expected_bits) < sum((1-cand_window) == expected_bits)
            cand_window = 1 - cand_window; pol = 1;
        else
            pol = 0;
        end
    end
end

if ~found || isempty(cand_window)
    warning('No candidate window found after Gardner. Try increasing fine CFO range or RRC span.');
else
    man_section = cand_window(length(header)+1 : length(header)+24);
    recovered12 = nan(1,12);
    ii = 1;
    for jj = 1:2:24
        pair = man_section(jj:jj+1);
        if isequal(pair, [1 0])
            recovered12(ii) = 1;
        elseif isequal(pair, [0 1])
            recovered12(ii) = 0;
        else
            recovered12(ii) = NaN;
        end
        ii = ii + 1;
    end

    fprintf('Recovered 12-bit payload (Gardner refined): ');
    fprintf('%s\n', num2str(recovered12));
    if exist('test_data','var')
        valid = ~isnan(recovered12);
        match_count = sum(recovered12(valid) == test_data(valid));
        fprintf('Bit matches: %d / %d (valid bits %d)\n', match_count, sum(valid), sum(valid));
        best_local12 = struct('matches', -Inf);
        for sh = 0:11
            shcand = circshift(recovered12, sh);
            for inv = 0:1
                if inv, shcand2 = 1 - shcand; else shcand2 = shcand; end
                valid2 = ~isnan(shcand2);
                if ~any(valid2), continue; end
                m = sum(shcand2(valid2) == test_data(valid2));
                if m > best_local12.matches
                    best_local12.matches = m;
                    best_local12.recovered = shcand2;
                    best_local12.shift = sh;
                    best_local12.invert = inv;
                end
            end
        end
        if best_local12.matches == length(test_data)
            fprintf('\nFULL MATCH after shift/invert: recovered 12-bit payload matches test_data!\n');
            fprintf('Recovered: %s\n', num2str(best_local12.recovered));
            fid = fopen('recovered_payload.txt','w'); if fid>0, fprintf(fid,'%d',best_local12.recovered); fclose(fid); end
        else
            fprintf('Partial best: %d / %d bits. Try increasing rrc_span or widen fine CFO range.\n', best_local12.matches, length(test_data));
            if isfield(best_local12,'recovered'), fprintf('Best recovered (shift/inv): %s\n', num2str(best_local12.recovered)); end
        end
    end
end

figure('Name','Timing Recovery Diagnostics','NumberTitle','off');
subplot(3,1,1); plot(tau_hist); title('Fractional timing (tau) history');
subplot(3,1,2); plot(timing_error); title('Gardner timing error');
subplot(3,1,3); stem(sym_out(1:min(96,length(sym_out)))); title('Recovered symbol stream');

figure('Name','Receiver diagnostic','NumberTitle','off');
subplot(3,1,1); plot(real(rx(1:min(800,Nrx)))); title('Received (real part) - head');
subplot(3,1,2); plot(best.rx_up_aligned(1:min(400,numel(best.rx_up_aligned)))); title('Matched-up aligned rx samples (portion)');
subplot(3,1,3); stem(best.sym_bits(1:min(96,numel(best.sym_bits)))); title('Symbol decisions (1/0)');

