function tests = test_system_multipath
%TEST_SYSTEM_MULTIPATH End-to-end receiver behaviour on multipath channels.
%   Exercises fixed profiles, CP timing modes, beyond-CP ISI, and pilot
%   tracking. Every statistical limit includes its justification below.
tests = functiontests(localfunctions);
end

function test_fixed_profiles_clean_all_rates(testCase)
rates = [6 9 12 18 24 36 48 54];
profiles = {'short', 'medium', 'long'};
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];

for pIdx = 1:numel(profiles)
    for k = 1:numel(rates)
        seed = 210000 + 1000 * pIdx + k;
        out = run_case(rates(k), profiles{pIdx}, Inf, 100, zero_cfg(), seed);
        verify_valid_result(testCase, out);
        verifyEqual(testCase, out.res.status, 'ok');
        verifyFalse(testCase, out.m.lost);
        verifyFalse(testCase, out.m.packetError);
        verifyEqual(testCase, out.m.bitErrors, 0);
        [status, ce, te, be, ev] = extract_metrics(out);
        statuses{end + 1} = status; %#ok<AGROW>
        cfoErr(end + 1) = ce; %#ok<AGROW>
        timeErr(end + 1) = te; %#ok<AGROW>
        bitErr(end + 1) = be; %#ok<AGROW>
        evm(end + 1) = ev; %#ok<AGROW>
    end
end

print_summary('MP short/medium/long no noise', 'all rates: 0 bit errors, status ok', ...
    statuses, cfoErr, timeErr, bitErr, evm);
end

function test_medium_30db_12mbps_95_percent(testCase)
nTrials = trial_count(40, 200);
nGood = 0;
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];

for t = 1:nTrials
    seed = 220000 + t;
    out = run_case(12, 'medium', 30, 100, zero_cfg(), seed);
    verify_valid_result(testCase, out);
    [status, ce, te, be, ev] = extract_metrics(out);
    statuses{end + 1} = status; %#ok<AGROW>
    cfoErr(end + 1) = ce; %#ok<AGROW>
    timeErr(end + 1) = te; %#ok<AGROW>
    bitErr(end + 1) = be; %#ok<AGROW>
    evm(end + 1) = ev; %#ok<AGROW>
    if ~out.m.lost && out.m.bitErrors == 0
        nGood = nGood + 1;
    end
end

print_summary('MP medium 30 dB 12 Mb/s', sprintf('>=95%% error-free (%d/%d)', nGood, nTrials), ...
    statuses, cfoErr, timeErr, bitErr, evm);

% The contract asks for at least 95% error-free packets. With 40 quick /
% 200 full independent fixed-seed trials, a true 99% success rate has a
% <1% chance of dropping below 95% (full mode is negligible); the observed
% limit is the contract's 95%, not a fitted value.
required = ceil(0.95 * nTrials);
verifyGreaterThanOrEqual(testCase, nGood, required, ...
    sprintf('%d/%d error-free is below 95%%', nGood, nTrials));
end

function test_beyond_cp_evm_worse_than_long(testCase)
mbps = 12;
seed = 230001;
cfg = zero_cfg();
outLong = run_case(mbps, 'long', Inf, 100, cfg, seed);
outBeyond = run_case(mbps, 'beyond_cp', Inf, 100, cfg, seed);
verify_valid_result(testCase, outLong);
verify_valid_result(testCase, outBeyond);
verifyFalse(testCase, outLong.m.lost);
verifyTrue(testCase, isfinite(outLong.m.evmDb));
verifyTrue(testCase, isfinite(outBeyond.m.evmDb), ...
    'beyond_cp EVM must be available for the comparison (packet not lost)');

% "Clearly worse" is set at a 10 dB EVM gap: a factor of 10 in RMS error
% power, far above the numerical floor of the noiseless long profile and
% large enough to be a real ISI penalty rather than a marginal difference.
marginDb = 10;
verifyGreaterThan(testCase, outBeyond.m.evmDb - outLong.m.evmDb, marginDb, ...
    sprintf('beyond_cp EVM %.2f dB is not %.1f dB worse than long EVM %.2f dB', ...
    outBeyond.m.evmDb, marginDb, outLong.m.evmDb));

print_summary('MP beyond_cp vs long EVM', ...
    sprintf('beyond_cp worse by >%g dB (long %.2f, beyond %.2f dB)', ...
    marginDb, outLong.m.evmDb, outBeyond.m.evmDb), ...
    {outLong.res.status, outBeyond.res.status}, ...
    [outLong.m.cfoErrHz outBeyond.m.cfoErrHz], ...
    [outLong.m.timingErr outBeyond.m.timingErr], ...
    [outLong.m.bitErrors outBeyond.m.bitErrors], ...
    [outLong.m.evmDb outBeyond.m.evmDb]);
end

function test_all_cp_modes_short_and_medium(testCase)
rates = [6 9 12 18 24 36 48 54];
profiles = {'short', 'medium'};
modes = {'off', 'first', 'multi'};
statuses = {};
cfoErr = [];
timeErr = [];
bitErr = [];
evm = [];

for mIdx = 1:numel(modes)
    for pIdx = 1:numel(profiles)
        cfg = zero_cfg();
        cfg.cpMode = modes{mIdx};
        for k = 1:numel(rates)
            seed = 240000 + 10000 * mIdx + 1000 * pIdx + k;
            out = run_case(rates(k), profiles{pIdx}, Inf, 100, cfg, seed);
            verify_valid_result(testCase, out);
            verifyTrue(testCase, isfield(out.res, 'cp'), 'res.cp field must exist');
            verifyEqual(testCase, out.res.status, 'ok', ...
                sprintf('cpMode %s, %s, rate %g', modes{mIdx}, profiles{pIdx}, rates(k)));
            verifyFalse(testCase, out.m.lost);
            verifyFalse(testCase, out.m.packetError);
            verifyEqual(testCase, out.m.bitErrors, 0, ...
                sprintf('cpMode %s, %s, rate %g', modes{mIdx}, profiles{pIdx}, rates(k)));
            [status, ce, te, be, ev] = extract_metrics(out);
            statuses{end + 1} = status; %#ok<AGROW>
            cfoErr(end + 1) = ce; %#ok<AGROW>
            timeErr(end + 1) = te; %#ok<AGROW>
            bitErr(end + 1) = be; %#ok<AGROW>
            evm(end + 1) = ev; %#ok<AGROW>
        end
    end
end

print_summary('MP cpMode off/first/multi', 'short & medium, all rates: 0 errors', ...
    statuses, cfoErr, timeErr, bitErr, evm);
end

function test_pilot_tracking_not_worse_than_off(testCase)
% Same payload, noise seed and channel for the paired on/off runs, so the
% comparison isolates the tracking switch. Extra trials over the singular
% requirement protect against one unusual noise draw deciding the sign.
nTrials = trial_count(4, 20);
errOn = 0;
errOff = 0;
evmOn = [];
evmOff = [];
statuses = {};
cfoErr = [];
timeErr = [];

for t = 1:nTrials
    seed = 250000 + t;
    cfgOff = zero_cfg();
    cfgOff.pilotTracking = false;
    cfgOn = zero_cfg();
    cfgOn.pilotTracking = true;

    outOff = run_case(12, 'medium', 20, 1500, cfgOff, seed);
    outOn = run_case(12, 'medium', 20, 1500, cfgOn, seed);
    verify_valid_result(testCase, outOff);
    verify_valid_result(testCase, outOn);

    errOff = errOff + failure_cost(outOff);
    errOn = errOn + failure_cost(outOn);
    if isfinite(outOff.m.evmDb), evmOff(end + 1) = outOff.m.evmDb; end %#ok<AGROW>
    if isfinite(outOn.m.evmDb), evmOn(end + 1) = outOn.m.evmDb; end %#ok<AGROW>
    statuses{end + 1} = outOn.res.status; %#ok<AGROW>
    cfoErr(end + 1) = outOn.m.cfoErrHz; %#ok<AGROW>
    timeErr(end + 1) = outOn.m.timingErr; %#ok<AGROW>
end

print_summary('MP pilot tracking on vs off', ...
    sprintf('1500 octets, 20 dB: on cost %g <= off cost %g', errOn, errOff), ...
    statuses, cfoErr, timeErr, [errOn errOff], ...
    [max_or_nan(evmOn) max_or_nan(evmOff)]);

verifyLessThanOrEqual(testCase, errOn, errOff, ...
    sprintf('pilot tracking on cost %g is worse than off cost %g', errOn, errOff));
end

% ---------- helpers ----------

function cfg = zero_cfg()
cfg = rx_config();
cfg.cpMode = 'multi';
cfg.pilotTracking = true;
end

function cost = failure_cost(out)
% A lost packet counts as every transmitted bit failing; received packets
% count their bit errors. This makes lost and wrong-data outcomes comparable.
if out.m.lost
    cost = out.m.nBits;
else
    cost = out.m.bitErrors;
end
end

function out = run_case(mbps, channel, snrDb, lengthOctets, cfg, seed)
sim = struct();
sim.mbps = mbps;
sim.lengthOctets = lengthOctets;
sim.psduBits = [];
sim.channel = channel;
sim.snrDb = snrDb;
sim.cfoHz = 0;
sim.nBefore = 0;
sim.nAfter = 100;
sim.seed = seed;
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
end

function [status, cfoErr, timeErr, bitErr, evm] = extract_metrics(out)
status = out.res.status;
cfoErr = out.m.cfoErrHz;
timeErr = out.m.timingErr;
bitErr = out.m.bitErrors;
evm = out.m.evmDb;
end

function print_summary(condition, expected, statuses, cfoErr, timeErr, bitErr, evm)
fprintf('%s | expected: %s | status: %s | CFO error: %.4g Hz | timing error: %.4g samples | bit errors/score: %.4g | EVM: %.3f dB\n', ...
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
