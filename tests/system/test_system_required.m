function tests = test_system_required
%TEST_SYSTEM_REQUIRED Required end-to-end receiver conditions (CONTRACTS_SYS.md).
%   Each test function exercises one numbered requirement from the brief and
%   prints one summary line with status, CFO/timing errors, bit errors and EVM.
tests = functiontests(localfunctions);
end

function test_condition_1_ideal(testCase)
rates = [6 9 12 18 24 36 48 54];
n = numel(rates);
statuses = cell(1, n);
cfoErr = NaN(1, n);
timeErr = NaN(1, n);
bitErr = NaN(1, n);
evm = NaN(1, n);

for k = 1:n
    seed = 1100 + k;
    out = run_case(rates(k), Inf, 0, 0, seed);
    verify_packet_clean(testCase, out);
    [statuses{k}, cfoErr(k), timeErr(k), bitErr(k), evm(k)] = extract_metrics(out);
end

print_summary('1 ideal', 'all rates: 0 bit errors, exact timing, |CFO err|<1 Hz', ...
    statuses, cfoErr, timeErr, bitErr, evm);
end

function test_condition_2_awgn(testCase)
rates = [6 9 12 18 24 36 48 54];
snrDb = 25;
nTrials = trial_count(40, 200);
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];
nErrorFree = zeros(1, numel(rates));

for k = 1:numel(rates)
    for t = 1:nTrials
        seed = 100000 + 1000 * k + t;
        out = run_case(rates(k), snrDb, 0, 0, seed);
        verify_valid_result(testCase, out);
        [status, ce, te, be, ev] = extract_metrics(out);
        statuses{end + 1} = status; %#ok<AGROW>
        cfoErr(end + 1) = ce; %#ok<AGROW>
        timeErr(end + 1) = te; %#ok<AGROW>
        bitErr(end + 1) = be; %#ok<AGROW>
        evm(end + 1) = ev; %#ok<AGROW>
        if ~out.m.lost && out.m.bitErrors == 0
            nErrorFree(k) = nErrorFree(k) + 1;
        end
    end
end

print_summary('2 AWGN 25 dB', sprintf('per rate >=95%% error-free (%d/%d overall)', ...
    sum(nErrorFree), numel(statuses)), statuses, cfoErr, timeErr, bitErr, evm);

% Each rate must reach 95% error-free. With 40 trials per rate (200 in full
% mode) the binomial tail below 95% is <1% when the true success rate is 99%;
% this is the reason for the trial count and the fixed 95% limit.
for k = 1:numel(rates)
    require_error_free_fraction(testCase, nErrorFree(k), nTrials, 0.95, rates(k));
end
end

function test_condition_3_timing_offset_only(testCase)
rates = [6 9 12 18 24 36 48 54];
offsets = [0 1 37 500];
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];

for k = 1:numel(rates)
    for j = 1:numel(offsets)
        seed = 300000 + 1000 * k + 3 * j;
        out = run_case(rates(k), Inf, 0, offsets(j), seed);
        verify_packet_clean(testCase, out);
        [status, ce, te, be, ev] = extract_metrics(out);
        statuses{end + 1} = status; %#ok<AGROW>
        cfoErr(end + 1) = ce; %#ok<AGROW>
        timeErr(end + 1) = te; %#ok<AGROW>
        bitErr(end + 1) = be; %#ok<AGROW>
        evm(end + 1) = ev; %#ok<AGROW>
    end
end

print_summary('3 timing offset only', 'all rates/offsets: 0 errors, exact timing, |CFO err|<1 Hz', ...
    statuses, cfoErr, timeErr, bitErr, evm);
end

function test_condition_4_cfo_only(testCase)
rates = [6 9 12 18 24 36 48 54];
cfos = [0 50e3 -50e3 200e3 -200e3 500e3 -500e3];
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];

for k = 1:numel(rates)
    for j = 1:numel(cfos)
        seed = 400000 + 1000 * k + 5 * j;
        out = run_case(rates(k), Inf, cfos(j), 0, seed);
        verify_packet_clean(testCase, out);
        [status, ce, te, be, ev] = extract_metrics(out);
        statuses{end + 1} = status; %#ok<AGROW>
        cfoErr(end + 1) = ce; %#ok<AGROW>
        timeErr(end + 1) = te; %#ok<AGROW>
        bitErr(end + 1) = be; %#ok<AGROW>
        evm(end + 1) = ev; %#ok<AGROW>
    end
end

print_summary('4 CFO only', 'all rates/CFOs: 0 errors, exact timing, |CFO err|<1 Hz', ...
    statuses, cfoErr, timeErr, bitErr, evm);
end

function test_condition_5_timing_offset_with_cfo(testCase)
rates = [6 9 12 18 24 36 48 54];
pairs = [1 50e3; 37 -200e3; 500 500e3; 1 -500e3];
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];

for k = 1:numel(rates)
    for j = 1:size(pairs, 1)
        seed = 500000 + 1000 * k + 7 * j;
        out = run_case(rates(k), Inf, pairs(j, 2), pairs(j, 1), seed);
        verify_packet_clean(testCase, out);
        [status, ce, te, be, ev] = extract_metrics(out);
        statuses{end + 1} = status; %#ok<AGROW>
        cfoErr(end + 1) = ce; %#ok<AGROW>
        timeErr(end + 1) = te; %#ok<AGROW>
        bitErr(end + 1) = be; %#ok<AGROW>
        evm(end + 1) = ev; %#ok<AGROW>
    end
end

print_summary('5 timing offset with CFO', 'all rates/pairs: 0 errors, exact timing, |CFO err|<1 Hz', ...
    statuses, cfoErr, timeErr, bitErr, evm);
end

function test_condition_6_awgn_with_timing_and_cfo(testCase)
rates = [6 9 12 18 24 36 48 54];
offsets = [1 37 500];
cfos = [-500e3 -200e3 -50e3 50e3 200e3 500e3];
snrDb = 25;
nTrials = trial_count(40, 200);
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];
nErrorFree = zeros(1, numel(rates));

for k = 1:numel(rates)
    for t = 1:nTrials
        off = offsets(mod(t - 1, numel(offsets)) + 1);
        cfo = cfos(mod(t - 1, numel(cfos)) + 1);
        seed = 600000 + 1000 * k + t;
        out = run_case(rates(k), snrDb, cfo, off, seed);
        verify_valid_result(testCase, out);
        [status, ce, te, be, ev] = extract_metrics(out);
        statuses{end + 1} = status; %#ok<AGROW>
        cfoErr(end + 1) = ce; %#ok<AGROW>
        timeErr(end + 1) = te; %#ok<AGROW>
        bitErr(end + 1) = be; %#ok<AGROW>
        evm(end + 1) = ev; %#ok<AGROW>
        if ~out.m.lost && out.m.bitErrors == 0
            nErrorFree(k) = nErrorFree(k) + 1;
        end
    end
end

print_summary('6 AWGN+timing+CFO 25 dB', sprintf('per rate >=95%% error-free (%d/%d overall)', ...
    sum(nErrorFree), numel(statuses)), statuses, cfoErr, timeErr, bitErr, evm);

% Same binomial-tail justification as condition 2: 40 quick / 200 full
% trials per rate make the <1% false-failure tail negligible at p>=0.99.
for k = 1:numel(rates)
    require_error_free_fraction(testCase, nErrorFree(k), nTrials, 0.95, rates(k));
end
end

function test_condition_7_cfo_near_limit(testCase)
rates = [6 9 12 18 24 36 48 54];
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];

% 600 and 620 kHz are inside the +/-625 kHz coarse range and must work.
for k = 1:numel(rates)
    for s = [-1 1]
        for mag = [600e3 620e3]
            seed = 700000 + 1000 * k + round(mag / 1e3) + 10 * (s + 1);
            out = run_case(rates(k), Inf, s * mag, 0, seed);
            verify_packet_clean(testCase, out);
            [status, ce, te, be, ev] = extract_metrics(out);
            statuses{end + 1} = status; %#ok<AGROW>
            cfoErr(end + 1) = ce; %#ok<AGROW>
            timeErr(end + 1) = te; %#ok<AGROW>
            bitErr(end + 1) = be; %#ok<AGROW>
            evm(end + 1) = ev; %#ok<AGROW>
        end
    end
end

% 640 and 700 kHz (both signs) wrap the coarse estimate by 1.25 MHz and
% must be reported lost, never accepted as an ok packet with wrong data.
for k = 1:numel(rates)
    for s = [-1 1]
        for mag = [640e3 700e3]
            seed = 710000 + 1000 * k + round(mag / 1e3) + 10 * (s + 1);
            out = run_case(rates(k), Inf, s * mag, 0, seed);
            verify_valid_result(testCase, out);
            [status, ce, te, be, ev] = extract_metrics(out);
            statuses{end + 1} = status; %#ok<AGROW>
            cfoErr(end + 1) = ce; %#ok<AGROW>
            timeErr(end + 1) = te; %#ok<AGROW>
            bitErr(end + 1) = be; %#ok<AGROW>
            evm(end + 1) = ev; %#ok<AGROW>

            coarseErr = out.res.cfoCoarse - out.truth.cfoHz;
            expectedCoarseErr = -sign(s * mag) * 1.25e6;
            % At nBefore = 0 the plateau is cut at the buffer start, so two LTF
            % samples enter its middle half and the noiseless estimate is off by
            % about 119 Hz. 1 kHz covers that, is far below the +/-156.25 kHz the
            % fine stage can correct, and still proves the 1.25 MHz shift.
            verifyLessThan(testCase, abs(coarseErr - expectedCoarseErr), 1e3, ...
                sprintf('rate %g, CFO %+g Hz: coarse estimate must be 1.25 MHz away', ...
                rates(k), s * mag));
            verifyTrue(testCase, out.m.lost, ...
                sprintf('rate %g, CFO %+g Hz must be reported lost', rates(k), s * mag));
            verifyTrue(testCase, isnan(out.m.bitErrors), ...
                sprintf('rate %g, CFO %+g Hz: lost packet bitErrors must be NaN', ...
                rates(k), s * mag));
            verifyTrue(testCase, out.m.lost || out.m.bitErrors == 0, ...
                'wrapped CFO must never be accepted with wrong data');
        end
    end
end

% At 20 dB, 615 kHz is close enough to the edge that noise can wrap it.
% Only report the failure rate; the contract does not set a threshold.
nTrials = trial_count(40, 200);
nFail = 0;
for t = 1:nTrials
    seed = 790000 + t;
    out = run_case(12, 20, 615e3, 0, seed);
    verify_valid_result(testCase, out);
    failed = out.m.lost || out.m.packetError || ~(out.m.bitErrors == 0);
    nFail = nFail + failed;
end

[status, ce, te, be, ev] = extract_metrics(out);
statuses{end + 1} = status;
cfoErr(end + 1) = ce;
timeErr(end + 1) = te;
bitErr(end + 1) = be;
evm(end + 1) = ev;

print_summary('7 CFO near coarse limit', sprintf(['600/620 kHz work; 640/700 wrap by 1.25 MHz ', ...
    'and are lost; 615 kHz@20dB fails %d/%d'], nFail, nTrials), ...
    statuses, cfoErr, timeErr, bitErr, evm);
end

% ---------- helpers ----------

function out = run_case(mbps, snrDb, cfoHz, nBefore, seed)
sim = struct();
sim.mbps = mbps;
sim.lengthOctets = 100;
sim.psduBits = [];
sim.channel = 'flat';
sim.snrDb = snrDb;
sim.cfoHz = cfoHz;
sim.nBefore = nBefore;
sim.nAfter = 100;
sim.seed = seed;
cfg = rx_config();
out = simulate_link(sim, cfg);
end

function n = trial_count(quickN, fullN)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    n = fullN;
else
    n = quickN;
end
end

function verify_valid_result(testCase, out)
requiredOut = {'sim', 'x', 'info', 'y', 'truth', 'res', 'm'};
for k = 1:numel(requiredOut)
    verifyTrue(testCase, isfield(out, requiredOut{k}), ...
        sprintf('simulate_link output missing field %s', requiredOut{k}));
end
requiredM = {'detected', 'lost', 'cfoErrHz', 'timingErr', 'nBits', ...
    'bitErrors', 'ber', 'packetError', 'evmDb'};
for k = 1:numel(requiredM)
    verifyTrue(testCase, isfield(out.m, requiredM{k}), ...
        sprintf('simulate_link m missing field %s', requiredM{k}));
end
requiredRes = {'ok', 'status', 'det', 'cfoCoarse', 'cfoFine', 'cfoTotal', ...
    'yCoarse', 'yFine', 'ltf', 'H', 'noiseVar', 'signal', 'cp', ...
    'signalStart', 'dataStart', 'Yraw', 'Xeq', 'g', 'v', 'phi', ...
    'mbps', 'lengthOctets', 'data', 'psduBits'};
for k = 1:numel(requiredRes)
    verifyTrue(testCase, isfield(out.res, requiredRes{k}), ...
        sprintf('receiver result missing field %s', requiredRes{k}));
end
end

function verify_packet_clean(testCase, out)
verify_valid_result(testCase, out);
verifyEqual(testCase, out.res.status, 'ok');
verifyFalse(testCase, out.m.lost);
verifyFalse(testCase, out.m.packetError);
verifyEqual(testCase, out.m.bitErrors, 0);
verifyEqual(testCase, out.m.timingErr, 0);
verifyTrue(testCase, isfinite(out.m.cfoErrHz));
verifyLessThan(testCase, abs(out.m.cfoErrHz), 1);
end

function [status, cfoErr, timeErr, bitErr, evm] = extract_metrics(out)
status = out.res.status;
cfoErr = out.m.cfoErrHz;
timeErr = out.m.timingErr;
bitErr = out.m.bitErrors;
evm = out.m.evmDb;
end

function require_error_free_fraction(testCase, nGood, nTotal, limit, mbps)
required = ceil(limit * nTotal);
verifyGreaterThanOrEqual(testCase, nGood, required, ...
    sprintf('rate %g: %d/%d error-free is below %.0f%%', ...
    mbps, nGood, nTotal, 100 * limit));
end

function print_summary(condition, expected, statuses, cfoErr, timeErr, bitErr, evm)
fprintf('%s | expected: %s | status: %s | CFO error: %.4g Hz | timing error: %.4g samples | bit errors: %.4g | EVM: %.3f dB\n', ...
    condition, expected, status_text(statuses), max_abs_or_nan(cfoErr), ...
    max_abs_or_nan(timeErr), sum_or_nan(bitErr), max_or_nan(evm));
end

function s = status_text(statuses)
if isempty(statuses)
    s = 'none';
    return;
end
u = unique(statuses, 'stable');
parts = cell(1, numel(u));
for k = 1:numel(u)
    parts{k} = sprintf('%s:%d', u{k}, sum(strcmp(statuses, u{k})));
end
s = strjoin(parts, ',');
end

function v = max_abs_or_nan(x)
x = x(isfinite(x));
if isempty(x)
    v = NaN;
else
    v = max(abs(x));
end
end

function v = max_or_nan(x)
x = x(isfinite(x));
if isempty(x)
    v = NaN;
else
    v = max(x);
end
end

function v = sum_or_nan(x)
x = x(isfinite(x));
if isempty(x)
    v = NaN;
else
    v = sum(x);
end
end
