function tests = test_ltf_timing
%TEST_LTF_TIMING Unit tests for LTF-based packet timing acquisition.
tests = functiontests(localfunctions);
end

function test_methods_with_known_offsets(testCase)
p = ofdm_params();
cfg = rx_config();
leads = [0, 37, 111];
methods = {'single', 'pair', 'firstpath'};
for k = 1:numel(leads)
    x = make_preamble(p, leads(k), 40);
    trueStart = 193 + leads(k);
    search = [trueStart - 20, trueStart + 20];
    for m = 1:numel(methods)
        cfg.ltfMethod = methods{m};
        out = ltf_timing(x, search, cfg, p);
        verifyTrue(testCase, out.found);
        verifyEqual(testCase, out.ltf1Start, trueStart);
        verifyEqual(testCase, out.ltf2Start, trueStart + 64);
        expectedD = (search(1):search(2))';
        verifySize(testCase, out.d, size(expectedD));
        verifyEqual(testCase, out.d(:), expectedD);
        verifyTrue(testCase, all(out.rho(:) >= 0));
        verifyTrue(testCase, all(out.rho(:) <= 1 + 1e-12));
    end
end
end

function test_second_peak_is_64_later_and_peak_is_one(testCase)
p = ofdm_params();
cfg = rx_config();
x = make_preamble(p, 20, 30);
trueStart = 193 + 20;
search = [trueStart - 25, trueStart + 25];
for m = 1:2
    if m == 1
        cfg.ltfMethod = 'single';
    else
        cfg.ltfMethod = 'pair';
    end
    out = ltf_timing(x, search, cfg, p);
    verifyTrue(testCase, out.found);
    idx1 = find(out.d == out.ltf1Start, 1);
    idx2 = find(out.d == out.ltf1Start + 64, 1);
    verifyEqual(testCase, out.rho(idx1), 1, 'AbsTol', 1e-10);
    if isempty(idx2)
        % 64 samples later might lie outside the search range itself; the
        % reported offset still comes from the full correlation vector.
    else
        verifyEqual(testCase, out.rho(idx2), 1, 'AbsTol', 1e-10);
    end
    verifyEqual(testCase, out.secondPeakOffset, 64);
    verifyEqual(testCase, out.ltf2Start - out.ltf1Start, 64);
end
end

function test_multipath_profiles_firstpath(testCase)
p = ofdm_params();
cfg = rx_config();
cfg.ltfMethod = 'firstpath';
base = [tx_stf(p); tx_ltf(p)];
names = {'flat', 'short', 'medium', 'long', 'beyond_cp'};
for k = 1:numel(names)
    h = channel_profiles(names{k});
    y = apply_multipath(base, h);
    search = [185, 225];
    out = ltf_timing(y, search, cfg, p);
    [expD, expFound] = independent_firstpath(y, search, cfg, p);
    verifyEqual(testCase, out.found, expFound);
    verifyEqual(testCase, out.ltf1Start, expD);
    if strcmp(names{k}, 'flat')
        verifyEqual(testCase, out.ltf1Start, 193);
    end
end
end

function test_awgn_timing_error_statistics(testCase)
p = ofdm_params();
cfg = rx_config();
cfg.ltfMethod = 'pair';
nTrials = trial_count(20, 100);
snrDb = 10;
x0 = make_preamble(p, 10, 30);
trueStart = 193 + 10;
search = [trueStart - 12, trueStart + 12];
sigPower = mean(abs(x0).^2);
stream = RandStream('mt19937ar', 'Seed', 20261);
nFound = 0;
errors = zeros(nTrials, 1);
for t = 1:nTrials
    x = apply_awgn(x0, snrDb, sigPower, stream);
    out = ltf_timing(x, search, cfg, p);
    if out.found
        nFound = nFound + 1;
        errors(t) = out.ltf1Start - trueStart;
    else
        errors(t) = NaN;
    end
end
foundRate = nFound / nTrials;
errFound = errors(isfinite(errors));
rmse = sqrt(mean(errFound.^2));
fprintf('LTF AWGN (%d dB): found rate %.4f, timing RMSE %.4f samples (%d trials)\n', ...
    snrDb, foundRate, rmse, nTrials);
% Correlation of a 64-sample reference has noise std sqrt(64 P sigma^2)
% against a signal peak 64 P.  At 10 dB that is 3.95% of the peak; the
% Chebyshev/union bound over ~25 search lags makes a false peak above the
% 0.2 threshold negligible.  The 0.5-sample RMSE bound allows occasional
% one-sample slips while rejecting systematic offset or multimple slips.
verifyGreaterThanOrEqual(testCase, foundRate, 0.98);
verifyLessThanOrEqual(testCase, rmse, 0.5);
end

function test_noise_only_is_not_found(testCase)
p = ofdm_params();
cfg = rx_config();
nTrials = trial_count(10, 60);
stream = RandStream('mt19937ar', 'Seed', 9173);
nFalse = 0;
for t = 1:nTrials
    noise = apply_awgn(zeros(400, 1), 0, 1, stream);
    out = ltf_timing(noise, [1, 260], cfg, p);
    if out.found
        nFalse = nFalse + 1;
    end
end
falseRate = nFalse / nTrials;
fprintf('LTF noise-only: false-alarm rate %.4f (%d trials)\n', ...
    falseRate, nTrials);
% For complex Gaussian noise the normalized correlation at one lag is
% approximately Beta(1,63); P(rho >= 0.2) = 0.8^63 ~ 8e-7.  Over at most
% 260 lags per trial the union bound is below 0.003 (full) and 0.002
% (quick), so zero false alarms is expected.
verifyEqual(testCase, nFalse, 0);
end

function test_out_of_range_search_is_clipped(testCase)
p = ofdm_params();
cfg = rx_config();
x = make_preamble(p, 0, 0);
trueStart = 193;

% Range starts before sample 1 and ends inside the packet.
out = ltf_timing(x, [-50, trueStart + 15], cfg, p);
verifyTrue(testCase, out.found);
verifyEqual(testCase, out.ltf1Start, trueStart);
verifyGreaterThanOrEqual(testCase, out.d(1), 1);
verifyLessThanOrEqual(testCase, out.d(end), numel(x) - 63);

% Range starts inside the packet and extends past its end.
out = ltf_timing(x, [trueStart - 10, numel(x) + 200], cfg, p);
verifyTrue(testCase, out.found);
verifyEqual(testCase, out.ltf1Start, trueStart);
verifyGreaterThanOrEqual(testCase, out.d(1), 1);
verifyLessThanOrEqual(testCase, out.d(end), numel(x) - 63);

% Entirely out of range: must return a not-found flag without error.
out = ltf_timing(x, [10000, 10100], cfg, p);
verifyFalse(testCase, out.found);
end

function x = make_preamble(p, nLead, nTrail)
base = [tx_stf(p); tx_ltf(p)];
x = [zeros(nLead, 1); base; zeros(nTrail, 1)];
end

function ref = ltf_reference(p)
ltf = tx_ltf(p);
ref = ltf(33:96);
end

function rho = independent_rho(x, d, ref)
% Independent direct implementation of the contract's rho(d) formula.
Eref = sum(abs(ref).^2);
if d < 1 || d + 63 > numel(x)
    rho = 0;
    return;
end
win = x(d:d + 63);
c = sum(win .* conj(ref));
Ex = sum(abs(win).^2);
if Ex <= 0
    rho = 0;
else
    rho = abs(c)^2 / (Eref * Ex);
end
end

function [expectedStart, expectedFound] = independent_firstpath(x, search, cfg, p)
ref = ltf_reference(p);
dVec = (search(1):search(2))';
rho = zeros(size(dVec));
rho2 = zeros(size(dVec));
for k = 1:numel(dVec)
    rho(k) = independent_rho(x, dVec(k), ref);
    rho2(k) = independent_rho(x, dVec(k) + 64, ref);
end
pairSum = rho + rho2;
[~, i0] = max(pairSum);
d0 = dVec(i0);
lo = max(search(1), d0 - 15);
candidates = find(dVec >= lo & dVec <= d0);
chosenIdx = candidates(find(pairSum(candidates) >= ...
    cfg.ltfPathRatio * pairSum(i0), 1));
if isempty(chosenIdx)
    chosenIdx = i0;
end
expectedStart = dVec(chosenIdx);
expectedFound = (rho(chosenIdx) + rho2(chosenIdx)) / 2 >= cfg.ltfThreshold;
end

function nTrials = trial_count(q, f)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    nTrials = f;
else
    nTrials = q;
end
end
