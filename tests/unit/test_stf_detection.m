function tests = test_stf_detection
tests = functiontests(localfunctions);
end

function test_stf_metric_matches_direct_loop(testCase)
stream = RandStream('mt19937ar', 'Seed', 101);
x = randn(stream, 140, 1) + 1j * randn(stream, 140, 1);
L = 64;
N = 16;
[P, M, E1, E2] = stf_metric(x, L, N);

D = numel(x) - L - N + 1;
P0 = zeros(D, 1);
E10 = zeros(D, 1);
E20 = zeros(D, 1);
for d = 1:D
    sP = 0;
    s1 = 0;
    s2 = 0;
    for n = 0:L - 1
        a = x(d + n);
        b = x(d + n + N);
        sP = sP + b * conj(a);
        s1 = s1 + abs(a)^2;
        s2 = s2 + abs(b)^2;
    end
    P0(d) = sP;
    E10(d) = s1;
    E20(d) = s2;
end
M0 = abs(P0).^2 ./ (E10 .* E20);

verifyEqual(testCase, numel(P), D);
verifyEqual(testCase, numel(E1), D);
verifyEqual(testCase, numel(E2), D);
verifyEqual(testCase, numel(M), D);
verifyEqual(testCase, P(:), P0, 'AbsTol', 1e-10);
verifyEqual(testCase, E1(:), E10, 'AbsTol', 1e-10);
verifyEqual(testCase, E2(:), E20, 'AbsTol', 1e-10);
verifyEqual(testCase, M(:), M0, 'AbsTol', 1e-12);
end

function test_stf_metric_zero_constant_short_empty(testCase)
L = 64;
N = 16;

% All-zero input must give zero metric, not NaN.
[P0, M0, E10, E20] = stf_metric(zeros(200, 1), L, N);
verifyTrue(testCase, all(P0 == 0));
verifyTrue(testCase, all(E10 == 0));
verifyTrue(testCase, all(E20 == 0));
verifyTrue(testCase, all(M0 == 0));
verifyFalse(testCase, any(isnan(M0)));

% Constant input has perfect lag-N correlation for every window.
[Pc, Mc, E1c, E2c] = stf_metric(ones(200, 1), L, N);
D = 200 - L - N + 1;
verifyEqual(testCase, numel(Pc), D);
verifyEqual(testCase, Pc(:), L * ones(D, 1), 'AbsTol', 1e-12);
verifyEqual(testCase, E1c(:), L * ones(D, 1), 'AbsTol', 1e-12);
verifyEqual(testCase, E2c(:), L * ones(D, 1), 'AbsTol', 1e-12);
verifyEqual(testCase, Mc(:), ones(D, 1), 'AbsTol', 1e-12);

% Too short for even one window, and empty input.
for x = {ones(L + N - 1, 1), zeros(0, 1)}
    [P, M, E1, E2] = stf_metric(x{1}, L, N);
    verifyTrue(testCase, isempty(P));
    verifyTrue(testCase, isempty(M));
    verifyTrue(testCase, isempty(E1));
    verifyTrue(testCase, isempty(E2));
end

% Short/empty signals must simply return not found.
cfg = rx_config();
for x = {zeros(L + N - 1, 1), zeros(0, 1), zeros(10, 1)}
    det = detect_packet(x{1}, cfg, ofdm_params());
    verifyFalse(testCase, det.found);
    verifyTrue(testCase, isempty(det.plateauStart));
    verifyTrue(testCase, isempty(det.plateauEnd));
    verifyTrue(testCase, isempty(det.cfoIdx));
end
end

function test_detect_packet_clean_offsets_plateau(testCase)
p = ofdm_params();
cfg = rx_config();
stream = RandStream('mt19937ar', 'Seed', 202);
bits = double(rand(stream, 64, 1) > 0.5);
packet = tx_packet(bits, 6);
stfEndOffset = p.stfLen - 1;

% Before the packet, the clean STF plateau must be near 1.
s = tx_stf(p);
xstf = [zeros(10, 1); s; zeros(10, 1)];
[~, M] = stf_metric(xstf, cfg.stfL, 16);
trueStart = 11;
plateau = trueStart:trueStart + p.stfLen - cfg.stfL - 16;
verifyGreaterThan(testCase, min(M(plateau)), 0.999);

offsets = [0, 5, 47];
for k = 1:numel(offsets)
    off = offsets(k);
    x = [zeros(off, 1); packet];
    det = detect_packet(x, cfg, p);
    trueStart = off + 1;
    trueEnd = trueStart + stfEndOffset;
    verifyTrue(testCase, det.found, sprintf('offset %d', off));
    verifyLessThanOrEqual(testCase, det.plateauStart, trueEnd);
    verifyGreaterThanOrEqual(testCase, det.plateauEnd, trueStart);
    verifyLessThanOrEqual(testCase, det.plateauStart, det.plateauEnd);
    % cfoIdx is in the middle half of the detected run; exact rounding is
    % not specified, so only containment and non-emptiness are checked.
    verifyFalse(testCase, isempty(det.cfoIdx));
    verifyTrue(testCase, all(det.cfoIdx >= det.plateauStart & ...
                             det.cfoIdx <= det.plateauEnd));
    verifyEqual(testCase, numel(det.P), numel(det.M));
    verifyEqual(testCase, numel(det.M), numel(x) - cfg.stfL - 16 + 1);
end
end

function test_detect_packet_detection_rate_vs_snr(testCase)
p = ofdm_params();
cfg = rx_config();
stream = RandStream('mt19937ar', 'Seed', 303);
bits = double(rand(stream, 64, 1) > 0.5);
packet = tx_packet(bits, 6);
if is_full_mode()
    trials = 100;
else
    trials = 12;
end
snrs = [20, 10, 5, 0, -5, -10, -15];
rates = zeros(size(snrs));
for k = 1:numel(snrs)
    hits = 0;
    for t = 1:trials
        cfgCh = struct('snrDb', snrs(k), 'stream', stream);
        y = run_channel(packet, cfgCh);
        det = detect_packet(y, cfg, p);
        % Correct detection: found and plateau overlaps the true STF.
        if det.found && det.plateauStart <= p.stfLen && det.plateauEnd >= 1
            hits = hits + 1;
        end
    end
    rates(k) = hits / trials;
    fprintf('STF detection: SNR %+5.1f dB -> %d/%d = %.3f\n', ...
        snrs(k), hits, trials, rates(k));
end
% At 20 dB AWGN the plateau metric is far from the 0.3 threshold; require
% at least 95% of trials. The low-SNR point is only required to be lower
% than the high-SNR point (binomial sampling error ~1/sqrt(trials)).
verifyGreaterThanOrEqual(testCase, rates(1), 0.95);
verifyGreaterThanOrEqual(testCase, rates(3), 0.95);
verifyGreaterThan(testCase, rates(1), rates(end));
end

function test_detect_packet_noise_false_alarms(testCase)
p = ofdm_params();
cfg = rx_config();
stream = RandStream('mt19937ar', 'Seed', 404);
if is_full_mode()
    trials = 300;
else
    trials = 30;
end
N = 2000;
falseAlarms = 0;
for t = 1:trials
    x = randn(stream, N, 1) + 1j * randn(stream, N, 1);
    det = detect_packet(x, cfg, p);
    if det.found
        falseAlarms = falseAlarms + 1;
    end
end
rate = falseAlarms / trials;
upper95 = 1 - 0.05^(1 / trials);
fprintf('STF noise-only false alarms: %d/%d = %.4f, exact 95%% upper bound %.4f\n', ...
    falseAlarms, trials, rate, upper95);
% With zero events in n independent trials, 1 - 0.05^(1/n) is the exact
% 95% upper confidence bound for the per-trial false-alarm probability
% (assuming binomial sampling; the rule of three, 3/n, is its large-n limit).
verifyEqual(testCase, falseAlarms, 0);
end

function test_detect_packet_short_burst_vs_full_stf(testCase)
p = ofdm_params();
cfg = rx_config();
cfg.stfL = 16;
cfg.stfMinRun = 32;
cfg.stfThreshold = 0.3;
stream = RandStream('mt19937ar', 'Seed', 808);
s = tx_stf(p);

% A 32-sample burst (two 16-sample repetitions) has mean power 10.
burst = repmat(s(1:16), 2, 1);
burst = burst * sqrt(10 / mean(abs(burst).^2));
full = s * sqrt(10 / mean(abs(s).^2));

% Partial-window effect: windows that only partly cover a strong periodic
% burst still have normalized metric above threshold, so the above-threshold
% run is about burst length minus 12 samples. For the 32-sample burst that
% stays below stfMinRun=32, while the 160-sample STF gives a long plateau.
nTrials = 50;
burstCrossed = 0;
burstFound = 0;
fullFound = 0;
for k = 1:nTrials
    noise = (randn(stream, 360, 1) + 1j * randn(stream, 360, 1)) / sqrt(2);
    xBurst = noise;
    xBurst(101:100 + numel(burst)) = xBurst(101:100 + numel(burst)) + burst;
    xFull = noise;
    xFull(101:100 + numel(full)) = xFull(101:100 + numel(full)) + full;

    [~, MBurst] = stf_metric(xBurst, cfg.stfL, 16);
    if max(MBurst) >= cfg.stfThreshold
        burstCrossed = burstCrossed + 1;
    end
    detBurst = detect_packet(xBurst, cfg, p);
    if detBurst.found
        burstFound = burstFound + 1;
    end
    detFull = detect_packet(xFull, cfg, p);
    if detFull.found
        fullFound = fullFound + 1;
    end
end
fprintf(['32-sample burst: %d/%d crossed threshold, %d/%d found; ', ...
         '160-sample STF: %d/%d found\n'], ...
        burstCrossed, nTrials, burstFound, nTrials, fullFound, nTrials);
verifyEqual(testCase, burstCrossed, nTrials);
verifyEqual(testCase, burstFound, 0);
verifyEqual(testCase, fullFound, nTrials);
end

function test_detect_packet_matches_first_valid_run(testCase)
p = ofdm_params();
cfg = rx_config();
stream = RandStream('mt19937ar', 'Seed', 909);
bits = double(rand(stream, 64, 1) > 0.5);
packet = tx_packet(bits, 6);
nTotal = 200;
nNoise = 40;
nFound = 0;
for k = 1:nTotal
    if k <= nNoise
        x = (randn(stream, 400, 1) + 1j * randn(stream, 400, 1)) / sqrt(2);
    else
        snrDb = mod(k - nNoise - 1, 7); % 0 to 6 dB
        x = run_channel(packet, struct('snrDb', snrDb, 'stream', stream));
    end
    [~, M] = stf_metric(x, cfg.stfL, 16);
    [expFound, expStart, expEnd] = first_valid_run(M, cfg.stfThreshold, ...
                                                    cfg.stfMinRun);
    det = detect_packet(x, cfg, p);
    verifyEqual(testCase, det.found, expFound, ...
        sprintf('signal %d found mismatch', k));
    if expFound
        nFound = nFound + 1;
        verifyEqual(testCase, det.plateauStart, expStart, ...
            sprintf('signal %d plateauStart', k));
        verifyEqual(testCase, det.plateauEnd, expEnd, ...
            sprintf('signal %d plateauEnd', k));
    else
        verifyTrue(testCase, isempty(det.plateauStart));
        verifyTrue(testCase, isempty(det.plateauEnd));
    end
end
fprintf('Detector/run comparison over %d signals: %d found\n', nTotal, nFound);
end

function [found, runStart, runEnd] = first_valid_run(M, threshold, minRun)
% Independent plain-loop reference for detect_packet's plateau rule.
found = false;
runStart = [];
runEnd = [];
M = M(:);
runLen = 0;
for d = 1:numel(M)
    if M(d) >= threshold
        runLen = runLen + 1;
        if runLen == minRun && ~found
            found = true;
            runStart = d - minRun + 1;
            runEnd = d;
        elseif runLen > minRun && found && runEnd == d - 1
            runEnd = d;
        end
    else
        runLen = 0;
    end
end
end

function tf = is_full_mode()
tf = strcmpi(getenv('OFDM_TEST_MODE'), 'full');
end
