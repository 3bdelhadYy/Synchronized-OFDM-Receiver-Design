function tests = test_agc
%TEST_AGC Unit tests of the automatic gain control against docs/AGC.md.
%   Levels are in dBFS: 0 dBFS means mean(|x|^2) = 1. Expected gains follow
%   from gain = target - input level; limits come from agc_config and AGC.md.
tests = functiontests(localfunctions);
end

function test_output_size_type_and_default_config(testCase)
x = noisy_buffer(-30, 20, 300, 200, 1);
[y, gainDb] = agc(x, agc_config());
verifySize(testCase, y, size(x));
verifySize(testCase, gainDb, size(x));
verifyClass(testCase, y, 'double');
verifyTrue(testCase, isreal(gainDb));
[y2, gainDb2] = agc(x);   % help text: agc_config() is the default
verifyEqual(testCase, y2, y);
verifyEqual(testCase, gainDb2, gainDb);
end

function test_output_is_input_times_gain_with_clipping(testCase)
% y = clip(x .* 10^(gainDb/20)); 1e-12 covers double rounding of one product.
levels = [-60 -12 10];
for k = 1:numel(levels)
    x = noisy_buffer(levels(k), 20, 333, 200, 10 + k);
    [y, gainDb] = agc(x, agc_config());
    z = x .* 10.^(gainDb/20);
    expected = complex(clip1(real(z)), clip1(imag(z)));
    verifyEqual(testCase, y, expected, 'AbsTol', 1e-12);
    cfgNoSat = agc_config();
    cfgNoSat.saturate = 0;
    [y, gainDb] = agc(x, cfgNoSat);
    verifyEqual(testCase, y, x .* 10.^(gainDb/20), 'RelTol', 1e-12);
end
end

function test_causality(testCase)
% The gain of a block depends only on earlier blocks, so changing samples from
% index k on must leave the gain up to the end of k's block, and y before k,
% exactly as they were.
x = noisy_buffer(-30, 20, 400, 300, 21);
[y, g] = agc(x, agc_config());
for k = [1 17 410 500 577 900]
    x2 = x;
    x2(k:end) = 30*x(end:-1:k);
    [y2, g2] = agc(x2, agc_config());
    blockEnd = min(16*ceil(k/16), numel(x));
    verifyEqual(testCase, g2(1:blockEnd), g(1:blockEnd), sprintf('change at %d', k));
    verifyEqual(testCase, y2(1:k-1), y(1:k-1), sprintf('change at %d', k));
end
end

function test_packet_settling_and_final_level(testCase)
% The gain must be settled before the LTF (160 samples after the start). AGC.md,
% 20 dB SNR: level -0.60..+0.64 dB around the target from the LTF on, no
% clipping. The level limit used here is 1 dB (the document's own settling
% criterion) because payload and noise differ from its trials.
offsets = pick([0 3 7 10 13 15], 0:15);
for level = [-60 -40 -20 0]
    for off = offsets
        [y, ~, last, fromLtf] = packet_after_noise(level, off);
        id = sprintf('level %d dBFS, offset %d', level, off);
        verifyLessThan(testCase, last, 160, id);
        outDb = 10*log10(mean(abs(y(fromLtf)).^2));
        verifyEqual(testCase, outDb, -12, 'AbsTol', 1, id);
        verifyLessThan(testCase, max(abs([real(y(fromLtf)); imag(y(fromLtf))])), 1, id);
    end
end
end

function test_packet_last_gain_change_bound(testCase)
% AGC.md, "Packet after noise": the packet starts off samples into block 1, the
% gain from block k applies 16k - off samples after the start, and an acquisition
% is 3 updates from the block r that (re)started it: last change = 16(r+2) - off.
% A restart needs a block that underestimates the level: partly filled (block 1
% only) or clipped (the 24 dB drop ends clipping at 20 dB SNR), so r <= 3 and
% last change <= 80 - off. A change of any size counts.
for level = [-60 -40 -20 0]
    for off = pick([0 3 7 10 13 15], 0:15)
        [~, ~, last] = packet_after_noise(level, off);
        verifyLessThanOrEqual(testCase, last, 80 - off, ...
            sprintf('level %d dBFS, offset %d', level, off));
    end
end
end

function test_clipped_block_starts_acquisition_from_3_db_rise(testCase)
% AGC.md: clipping caps the measured level, so a heavily clipped block starts an
% acquisition from a 3 dB rise. Constant-envelope signal with |I| = |Q|: the gain
% is set at -40 dBFS (28 dB); two 5 dB rises leave it and raise the reference to
% -30 dBFS; then 0 dBFS clips every value, which reads 3.01 - 28 = -25 dBFS, a
% rise of only 5 dB. It must still be acquired: gain -12 dB after 3 updates.
level = @(dB, n) 10^(dB/20) * exp(1i*pi/4) * (1i.^(0:n-1).');
x = [level(-40, 320); level(-35, 160); level(-30, 160); level(0, 320)];
[y, g] = agc(x, agc_config());
verifyEqual(testCase, g(321:640), repmat(28, 320, 1), 'AbsTol', 0.01);
verifyEqual(testCase, g(640 + 49:end), repmat(-12, 320 - 48, 1), 'AbsTol', 0.01);
verifyEqual(testCase, 10*log10(mean(abs(y(640 + 49:end)).^2)), -12, 'AbsTol', 0.01);
end

function test_level_steps(testCase)
% STF signal without noise: the block power is exact, so the final gain is
% target - level (0.01 dB covers powerMin and rounding). AGC.md table gives the
% last change for each step; a step inside a block can add up to 15 samples.
%        from   to  documented last change (samples)
steps = [ -40  -20   65
          -20  -40   81
          -50    0   65
            0  -50   97];
for k = 1:size(steps, 1)
    for off = pick([0 5 11 15], 0:15)
        nA = 640 + off;
        x = [stf_signal(steps(k,1), nA); stf_signal(steps(k,2), 800)];
        [~, g] = agc(x, agc_config());
        id = sprintf('step %d to %d dBFS, offset %d', steps(k,1), steps(k,2), off);
        verifyEqual(testCase, g(nA), -12 - steps(k,1), 'AbsTol', 0.01, id);
        verifyEqual(testCase, g(end), -12 - steps(k,2), 'AbsTol', 0.01, id);
        last = find(abs(diff(g(nA+1:end))) > 1e-9, 1, 'last');
        verifyLessThanOrEqual(testCase, last, steps(k,3) + 15*(off > 0), id);
    end
end
end

function test_small_steps_are_ignored(testCase)
% AGC.md: frozen, level changes below 6 dB leave the gain unchanged.
for delta = [-5 -3 3 5]
    for off = [0 7]
        nA = 640 + off;
        x = [stf_signal(-30, nA); stf_signal(-30 + delta, 800)];
        [~, g] = agc(x, agc_config());
        id = sprintf('step %+d dB, offset %d', delta, off);
        verifyEqual(testCase, g(321:end), repmat(18, numel(x) - 320, 1), ...
            'AbsTol', 0.01, id);
    end
end
end

function test_zero_empty_and_very_low_input(testCase)
cfg = agc_config();
[y, g] = agc(zeros(1000, 1), cfg);
verifyEqual(testCase, y, zeros(1000, 1));
verify_gain_valid(testCase, g);
verifyEqual(testCase, g(end), cfg.maxGainDb);

[y, g] = agc(zeros(0, 1), cfg);
verifyEmpty(testCase, y);
verifyEmpty(testCase, g);

for level = [-90 -200 -4000]
    x = 10^(level/20) * unit_noise(2000, 31);
    [y, g] = agc(x, cfg);
    verifyTrue(testCase, all(isfinite(y)));
    verify_gain_valid(testCase, g);
    verifyEqual(testCase, g(161:end), repmat(cfg.maxGainDb, 1840, 1));
end

% Fewer samples than one block.
[y, g] = agc(0.01*unit_noise(5, 32), cfg);
verifySize(testCase, y, [5 1]);
verify_gain_valid(testCase, g);

% AGC.md: zero followed by 0 dBFS is settled 64 samples after the onset.
x = [zeros(640, 1); stf_signal(0, 640)];
[~, g] = agc(x, cfg);
verifyEqual(testCase, g(640 + 65:end), repmat(-12, 640 - 64, 1), 'AbsTol', 0.01);
end

function test_noise_only(testCase)
% AGC.md: constant gain and output at -12 dBFS. The gain is set on one block of
% 16 noise samples, whose power has a standard deviation of about 1.1 dB, so
% 4 dB is more than 3.5 standard deviations.
nSeeds = pick_n(10, 200);
for level = [-40 -15]
    for s = 1:nSeeds
        x = 10^(level/20) * unit_noise(4000, 1000*s - level);
        [y, g] = agc(x, agc_config());
        id = sprintf('level %d dBFS, seed %d', level, s);
        verifyEqual(testCase, max(g(161:end)) - min(g(161:end)), 0, id);
        verifyEqual(testCase, g(end), -12 - level, 'AbsTol', 4, id);
        verifyEqual(testCase, 10*log10(mean(abs(y(161:end)).^2)), -12, 'AbsTol', 4, id);
    end
end
end

function test_gain_constant_from_ltf_to_packet_end(testCase)
% The channel estimate includes the gain, so it must not change after the LTF
% starts (AGC.md: no change at any tested SNR).
nTrials = pick_n(8, 100);
for snrDb = [5 10 20]
    for t = 1:nTrials
        level = -30;
        if mod(t, 2) == 0
            level = -50;
        end
        start = 401 + mod(5*t, 16);
        [x, len] = noisy_buffer(level, snrDb, start - 1, 200, 2000 + 100*snrDb + t);
        [~, g] = agc(x, agc_config());
        gp = g(start + 160:start + len - 1);
        verifyEqual(testCase, max(gp) - min(gp), 0, ...
            sprintf('SNR %d dB, trial %d', snrDb, t));
    end
end
end

function test_release_for_second_packet(testCase)
% 320 samples is the shortest 802.11a gap between a packet and its reply; the
% document needs at least 64 quiet samples. Level limit 1 dB as for one packet.
pairs = [0 -40; -40 0; -20 -23; -20 -30];
for k = 1:size(pairs, 1)
    for gap = [320 325 400]
        [a, len] = packet_at(pairs(k,1), 3000 + k);
        b = packet_at(pairs(k,2), 4000 + k);
        start2 = 400 + len + gap + 1;
        x = [zeros(400, 1); a; zeros(gap, 1); b; zeros(200, 1)];
        x = x + 10^((min(pairs(k,:)) - 20)/20) * unit_noise(numel(x), 5000 + k);
        [y, g] = agc(x, agc_config());
        second = start2 + 160:start2 + len - 1;
        id = sprintf('levels %d then %d dBFS, gap %d', pairs(k,1), pairs(k,2), gap);
        verifyEqual(testCase, max(g(second)) - min(g(second)), 0, id);
        verifyEqual(testCase, 10*log10(mean(abs(y(second)).^2)), -12, 'AbsTol', 1, id);
    end
end
end

function test_gain_limits_reached_and_respected(testCase)
cfg = agc_config();
verifyEqual(testCase, [cfg.minGainDb cfg.maxGainDb], [-20 50]);
[~, gHigh] = agc(stf_signal(60, 800), cfg);
[~, gLow] = agc(stf_signal(-90, 800), cfg);
verify_gain_valid(testCase, gHigh);
verify_gain_valid(testCase, gLow);
verifyEqual(testCase, gHigh(end), -20);
verifyEqual(testCase, gLow(end), 50);

% Other limits from the settings must be obeyed too.
cfg.minGainDb = -6;
cfg.maxGainDb = 12;
[~, g] = agc([stf_signal(-60, 800); stf_signal(10, 800)], cfg);
verifyGreaterThanOrEqual(testCase, min(g), -6);
verifyLessThanOrEqual(testCase, max(g), 12);
verifyEqual(testCase, g(800), 12);
verifyEqual(testCase, g(end), -6);
end

% ---------- helpers ----------

function verify_gain_valid(testCase, g)
verifyTrue(testCase, all(isfinite(g)));
verifyGreaterThanOrEqual(testCase, min(g), -20);
verifyLessThanOrEqual(testCase, max(g), 50);
end

function v = clip1(v)
v = min(max(v, -1), 1);
end

function w = unit_noise(n, seed)
% Complex Gaussian noise with mean(|w|^2) = 1 (in expectation).
s = RandStream('mt19937ar', 'Seed', seed);
w = complex(randn(s, n, 1), randn(s, n, 1)) / sqrt(2);
end

function [x, len] = packet_at(levelDb, seed)
s = RandStream('mt19937ar', 'Seed', seed);
psdu = double(rand(s, 800, 1) > 0.5);
x = tx_packet(psdu, 12, [1 0 1 1 1 0 1]);
x = x * 10^(levelDb/20) / sqrt(mean(abs(x).^2));
len = numel(x);
end

function [x, len] = noisy_buffer(levelDb, snrDb, nBefore, nAfter, seed)
pkt = packet_at(levelDb, seed);
len = numel(pkt);
x = [zeros(nBefore, 1); pkt; zeros(nAfter, 1)];
x = x + 10^((levelDb - snrDb)/20) * unit_noise(numel(x), seed + 7);
end

function [y, g, last, fromLtf] = packet_after_noise(level, off)
% Packet at 20 dB SNR starting off samples after a block boundary. last is the
% 0-based sample index, counted from the packet start, of the final gain.
start = 401 + off;
[x, len] = noisy_buffer(level, 20, start - 1, 200, 100 + off - level);
[y, g] = agc(x, agc_config());
last = find(abs(diff(g(start:start + len - 1))) > 1e-9, 1, 'last');
if isempty(last)
    last = 0;
end
fromLtf = (start + 160):(start + len - 1);
end

function x = stf_signal(levelDb, n)
% The short training field repeats every 16 samples, so every block of 16
% samples of this signal has exactly the power of one period.
pkt = packet_at(0, 1);
period = pkt(17:32);
period = period * 10^(levelDb/20) / sqrt(mean(abs(period).^2));
x = repmat(period, ceil(n/16), 1);
x = x(1:n);
end

function v = pick(quickValue, fullValue)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    v = fullValue;
else
    v = quickValue;
end
end

function n = pick_n(quickN, fullN)
n = pick(quickN, fullN);
end
