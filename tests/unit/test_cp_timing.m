function tests = test_cp_timing
%TEST_CP_TIMING Unit tests for CP-based OFDM symbol timing.
tests = functiontests(localfunctions);
end

function test_known_symbol_boundaries(testCase)
p = ofdm_params();
cfg = rx_config();
lead = 20;
trail = 20;
nSym = 4;
x = make_ofdm_signal(p, nSym, 11, lead, trail);
nominalStart = lead + 1;
for m = 0:1
    start = nominalStart + 80 * m;
    nUse = nSym - m;
    out = cp_timing(x, start, nUse, cfg, p);
    verifyTrue(testCase, out.valid);
    verifyEqual(testCase, out.offset, 0);
    verifyEqual(testCase, out.symStart, start);
    verifyEqual(testCase, out.nUsed, nUse);
    expectedOffsets = (-cfg.cpSearch:cfg.cpSearch)';
    verifyEqual(testCase, out.offsets(:), expectedOffsets);
    verifySize(testCase, out.metric, size(expectedOffsets));
    verifyTrue(testCase, all(out.metric >= 0 & out.metric <= 1 + 1e-12));
    peakIdx = find(out.offsets == out.offset, 1);
    verifyEqual(testCase, out.metric(peakIdx), 1, 'AbsTol', 1e-10);
end
end

function test_shifted_nominal_start_is_corrected(testCase)
p = ofdm_params();
cfg = rx_config();
lead = 50;
trail = 30;
nSym = 4;
x = make_ofdm_signal(p, nSym, 29, lead, trail);
trueStart = lead + 1;
deltas = [-cfg.cpSearch, -2, -1, 2, cfg.cpSearch];
for k = 1:numel(deltas)
    nominalStart = trueStart + deltas(k);
    out = cp_timing(x, nominalStart, nSym, cfg, p);
    verifyTrue(testCase, out.valid);
    verifyEqual(testCase, out.offset, -deltas(k));
    verifyEqual(testCase, out.symStart, trueStart);
    verifyEqual(testCase, out.nUsed, nSym);
    peakIdx = find(out.offsets == out.offset, 1);
    verifyEqual(testCase, out.metric(peakIdx), 1, 'AbsTol', 1e-10);
end
end

function test_metric_shape_matches_contract(testCase)
p = ofdm_params();
cfg = rx_config();
lead = 30;
trail = 30;
nSym = 8;
x = make_ofdm_signal(p, nSym, 53, lead, trail);
nominalStart = lead + 1;
out = cp_timing(x, nominalStart, nSym, cfg, p);

offsets = (-cfg.cpSearch:cfg.cpSearch)';
verifyEqual(testCase, out.offsets(:), offsets);
verifySize(testCase, out.metric, size(offsets));
expectedMetric = independent_cp_metric(x, nominalStart, nSym, offsets, p);
verifyEqual(testCase, out.metric(:), expectedMetric, 'AbsTol', 1e-10);

% Shape: peak of one at the true boundary, lower symmetric shoulders.
idx0 = find(offsets == 0, 1);
idxP1 = find(offsets == 1, 1);
idxM1 = find(offsets == -1, 1);
idxPEdge = find(offsets == cfg.cpSearch, 1);
idxMEdge = find(offsets == -cfg.cpSearch, 1);
verifyEqual(testCase, out.metric(idx0), 1, 'AbsTol', 1e-10);
verifyLessThan(testCase, out.metric(idxP1), out.metric(idx0));
verifyLessThan(testCase, out.metric(idxM1), out.metric(idx0));
verifyLessThan(testCase, out.metric(idxPEdge), out.metric(idxP1));
verifyLessThan(testCase, out.metric(idxMEdge), out.metric(idxM1));
verifyEqual(testCase, out.offset, 0);
end

function test_awgn_timing_statistics(testCase)
p = ofdm_params();
cfg = rx_config();
lead = 40;
trail = 30;
nSym = 12;
snrDb = 18;
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    nTrials = 200;
else
    nTrials = 40;
end
x0 = make_ofdm_signal(p, nSym, 97, lead, trail);
nominalStart = lead + 1;
sigPower = mean(abs(x0).^2);
stream = RandStream('mt19937ar', 'Seed', 424242);
errors = zeros(nTrials, 1);
for t = 1:nTrials
    x = apply_awgn(x0, snrDb, sigPower, stream);
    out = cp_timing(x, nominalStart, nSym, cfg, p);
    errors(t) = out.offset;
end
exactRate = mean(errors == 0);
rmse = sqrt(mean(errors.^2));
fprintf('CP timing AWGN (%d dB): exact rate %.4f, RMSE %.4f samples (%d trials)\n', ...
    snrDb, exactRate, rmse, nTrials);
% The CP correlation uses M = 16*nSym = 192 matching samples.  At 18 dB
% its normalized noise std is about sqrt(2/(M*SNR)) = 0.013, while the
% adjacent offset lowers the coherent fraction by 1/16 = 0.0625, about
% 4.8 sigma.  The union bound over trials is negligible, so 0.95 exact
% and 0.5-sample RMSE are very loose limits.
verifyGreaterThanOrEqual(testCase, exactRate, 0.95);
verifyLessThanOrEqual(testCase, rmse, 0.5);
end

function test_valid_fft_backoff_channel_lengths(testCase)
p = ofdm_params();
lengths = [1, 9, 16, 17, 25];
for k = 1:numel(lengths)
    L = lengths(k);
    maxBackoff = p.Ncp - (L - 1);
    if maxBackoff >= 0
        expected = (0:maxBackoff)';
    else
        expected = zeros(0, 1);
    end
    b = valid_fft_backoff(L, p);
    if isempty(expected)
        verifyTrue(testCase, isempty(b));
    else
        verifyTrue(testCase, isvector(b));
    end
    verifyEqual(testCase, b(:), expected);
end
end

function test_isi_free_windows_on_medium_channel(testCase)
p = ofdm_params();
cfg = rx_config(); %#ok<NASGU>
r = rate_params(6);
nSym = 4;
stream = RandStream('mt19937ar', 'Seed', 808);
bits = double(rand(stream, 48 * nSym, 1) > 0.5);
dataSyms = reshape(map_symbols(bits, r), 48, nSym);
[x, grid] = ofdm_modulate(dataSyms, 1, p);
h = channel_profiles('medium');
y = apply_multipath(x, h);
D = numel(h) - 1;
validBackoffs = 0:(p.Ncp - D);
k = (0:63)';
H = exp(-1j * 2 * pi * (k * (0:D)) / 64) * h(:);
m = 1;  % use the second symbol so previous and next symbols exist
usefulStart = 1 + 80 * m + p.Ncp;
S = grid(:, m + 1);

maxInsideErr = 0;
for b = validBackoffs
    w = usefulStart - b;
    Y = fft(y(w:w + 63));
    pred = S .* H .* exp(-1j * 2 * pi * k * b / 64);
    relErr = norm(Y - pred) / norm(pred);
    maxInsideErr = max(maxInsideErr, relErr);
    verifyLessThan(testCase, relErr, 1e-8);
end

outside = [validBackoffs(end) + 1, p.Ncp, -1];
for b = outside
    w = usefulStart - b;
    Y = fft(y(w:w + 63));
    pred = S .* H .* exp(-1j * 2 * pi * k * b / 64);
    relErr = norm(Y - pred) / norm(pred);
    % Outside the valid range delayed paths pull in previous-symbol
    % samples (or the window leaves the symbol), so the error is many
    % orders of magnitude above the floating-point inside error.
    verifyGreaterThan(testCase, relErr, max(1e-3, 100 * maxInsideErr));
end
end

function x = make_ofdm_signal(p, nSym, seed, lead, trail)
r = rate_params(6);
stream = RandStream('mt19937ar', 'Seed', seed);
bits = double(rand(stream, 48 * nSym, 1) > 0.5);
dataSyms = reshape(map_symbols(bits, r), 48, nSym);
core = ofdm_modulate(dataSyms, 1, p);
x = [zeros(lead, 1); core; zeros(trail, 1)];
end

function metric = independent_cp_metric(x, nominalStart, nSym, offsets, p)
metric = zeros(numel(offsets), 1);
for k = 1:numel(offsets)
    start = nominalStart + offsets(k);
    Psum = 0;
    E1 = 0;
    E2 = 0;
    for m = 0:nSym - 1
        s = start + p.Nsym * m;
        if s >= 1 && s + p.Nsym - 1 <= numel(x)
            cpIdx = s:s + p.Ncp - 1;
            tailIdx = s + p.Nfft:s + p.Nsym - 1;
            Psum = Psum + sum(x(tailIdx) .* conj(x(cpIdx)));
            E1 = E1 + sum(abs(x(cpIdx)).^2);
            E2 = E2 + sum(abs(x(tailIdx)).^2);
        end
    end
    if E1 > 0 && E2 > 0
        metric(k) = abs(Psum) / sqrt(E1 * E2);
    end
end
end
