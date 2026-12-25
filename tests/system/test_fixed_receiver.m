function tests = test_fixed_receiver
%TEST_FIXED_RECEIVER receiver_fixed against receiver on the same packets.
%   Bounds come from docs/FIXED_POINT.md (sections 2, 6 and 7) and the result
%   contract of docs/CONTRACTS_SYS.md.
tests = functiontests(localfunctions);
end

function test_clean_packets_all_rates(testCase)
% CFO difference at the default 8 input bits, 8 table bits, 8 CORDIC iterations:
% CORDIC atan(2^-7) on the fine lag (389 Hz) and its data path (13 Hz), word
% (0.6 Hz) and table truncation (76 Hz), plus the largest errors documented for
% 8-bit input (224 Hz) and 8-bit table (89 Hz): 800 Hz.
% Timing: the document reports identical LTF and SIGNAL starts.
rates = [6 9 12 18 24 36 48 54];
s = stream(1);
for k = 1:numel(rates)
    for t = 1:pick(2, 12)
        cfo = (2*rand(s) - 1)*500e3;
        out = one_packet(rates(k), 'flat', Inf, cfo, randi(s, 600), 1000 + 100*k + t);
        res = run_fixed(out.y);
        id = sprintf('%d Mbit/s, CFO %.0f Hz', rates(k), cfo);
        verify_same_sync(testCase, res, out, 800, 1, id);
        verify_wide_sync(testCase, out, id);
        verifyTrue(testCase, error_free(out.res, out), ['float ' id]);
        verifyTrue(testCase, error_free(res, out), ['fixed ' id]);
        verify_nominal_overflow(testCase, res, out.y, id);
    end
end
end

function test_20_db_with_timing_offset_and_cfo(testCase)
% Document section 7: at 20 dB both decode everything with the same starts. The
% CFO bound is that of the clean packets.
rates = [6 12 24 36];
cfos = [0 200e3 -200e3 500e3];
s = stream(2);
for k = 1:numel(rates)
    for t = 1:pick(12, 60)
        cfo = cfos(mod(t - 1, numel(cfos)) + 1);
        out = one_packet(rates(k), 'flat', 20, cfo, randi(s, 700), 2000 + 100*k + t);
        res = run_fixed(out.y);
        id = sprintf('%d Mbit/s, CFO %.0f Hz, trial %d', rates(k), cfo, t);
        verify_same_sync(testCase, res, out, 800, 1, id);
        verifyTrue(testCase, error_free(out.res, out), ['float ' id]);
        verifyTrue(testCase, error_free(res, out), ['fixed ' id]);
        verify_nominal_overflow(testCase, res, out.y, id);
    end
end
end

function test_multipath_same_starts(testCase)
% Document section 7: short, medium, long at 20 dB, CFO 200 kHz, all decoded by
% both with the same LTF and SIGNAL starts.
names = {'short', 'medium', 'long'};
for k = 1:numel(names)
    for t = 1:pick(5, 30)
        out = one_packet(12, names{k}, 20, 200e3, 100, 3000 + 100*k + t);
        res = run_fixed(out.y);
        id = sprintf('%s, trial %d', names{k}, t);
        verify_same_sync(testCase, res, out, 800, 1, id);
        verify_wide_sync(testCase, out, id);
        verifyTrue(testCase, error_free(res, out), id);
    end
end
end

function test_noise_only(testCase)
s = stream(3);
for k = 1:pick(30, 200)
    level = 10^(-(mod(k, 3)*20)/20);      % packet level, and 20 and 40 dB below
    x = level*sqrt(52)/64/sqrt(2)*complex(randn(s, 2000, 1), randn(s, 2000, 1));
    ref = receiver(x, rx_config(), ofdm_params());
    res = run_fixed(x);
    verifyEqual(testCase, res.status, 'no_packet', sprintf('buffer %d', k));
    verifyEqual(testCase, res.status, ref.status, sprintf('buffer %d', k));
    verify_fields(testCase, res, ref);
end
end

function test_weak_noise_only(testCase)
% Noise from -60 to 0 dBFS (complex power at the converter). Around -53 dBFS it is
% 0.2 LSB RMS per part of the 8-bit converter, where rounding leaves a few values
% that can look periodic (hence 2 dB steps there); noise is never to be detected.
s = stream(4);
fx = fixed_config();
for levelDb = [-60:2:-44, -40:10:0]
    nDetected = 0;
    for k = 1:pick(20, 100)
        x = 10^(levelDb/20)/fx.inputGain/sqrt(2) * ...
            complex(randn(s, 2000, 1), randn(s, 2000, 1));
        res = run_fixed(x);
        nDetected = nDetected + ~strcmp(res.status, 'no_packet');
    end
    verifyEqual(testCase, nDetected, 0, sprintf('noise at %d dBFS', levelDb));
end
end

function test_empty_zero_short_and_truncated_input(testCase)
out = one_packet(12, 'flat', Inf, 100e3, 100, 41);
inputs = {zeros(0,1), zeros(1000,1), zeros(10,1), out.y(1:10), out.y(1:101), ...
    out.y(1:250), out.y(1:430), out.y(1:600), out.y(1:1500)};
for k = 1:numel(inputs)
    ref = receiver(inputs{k}, rx_config(), ofdm_params());
    res = run_fixed(inputs{k});
    id = sprintf('input %d (%d samples)', k, numel(inputs{k}));
    verifyEqual(testCase, res.status, ref.status, id);
    verifyFalse(testCase, res.ok, id);
    verify_fields(testCase, res, ref);
    if k <= 4
        verifyEqual(testCase, res.status, 'no_packet', id);
    end
end
end

function test_result_fields_and_overflow_record(testCase)
out = one_packet(24, 'flat', 25, 150e3, 100, 42);
res = run_fixed(out.y);
verify_fields(testCase, res, out.res);
for name = {'yCoarse', 'yFine', 'H', 'Xeq', 'psduBits'}
    verifySize(testCase, res.(name{1}), size(out.res.(name{1})), name{1});
end
end

function test_overflow_counts_for_overdriven_input(testCase)
% Only the converter can saturate (document section 2). Its count is the number
% of I and Q values that round outside the converter range.
out = one_packet(12, 'flat', 30, 100e3, 100, 43);
for over = [4 20]
    fx = fixed_config();
    fx.inputGain = over*fx.inputGain;
    expected = count_clips(out.y, fx);
    res = receiver_fixed(out.y, rx_config(), ofdm_params(), fx);
    id = sprintf('gain x%d', over);
    verifyGreaterThan(testCase, expected, 0, id);
    verifyEqual(testCase, res.overflow.input, expected, id);
    verifyEqual(testCase, res.overflowCount, expected, id);
end
end

function test_coarse_input_widths_are_clearly_worse(testCase)
% Clean packets: documented CFO rms error 1087 Hz (4 bits), 364 Hz (6 bits),
% 6.9 Hz (12 bits). Required factors 10 and 5 leave a margin of at least 10.
n = pick(10, 40);
widths = [4 6 12];
err = NaN(n, numel(widths));
s = stream(5);
for t = 1:n
    cfo = (2*rand(s) - 1)*500e3;
    out = one_packet(12, 'flat', Inf, cfo, randi(s, 600), 5000 + t);
    for k = 1:numel(widths)
        fx = wide();
        fx.inputBits = widths(k);
        res = receiver_fixed(out.y, rx_config(), ofdm_params(), fx);
        verifyNotEmpty(testCase, res.cfoTotal, sprintf('%d bits', widths(k)));
        if ~isempty(res.cfoTotal)
            err(t,k) = res.cfoTotal - cfo;
        end
    end
end
e = rms(err);
fprintf('CFO rms error at 4/6/12 input bits: %.1f / %.1f / %.1f Hz\n', e);
verifyGreaterThan(testCase, e(1), 10*e(3));
verifyGreaterThan(testCase, e(2), 5*e(3));
end

function test_agc_output_with_unit_input_gain(testCase)
% AGC.md / FIXED_POINT.md: after agc() use inputGain = 1; all packets decoded.
fx = fixed_config();
fx.inputGain = 1;
for level = [-60 -30 -12 0]
    for t = 1:pick(5, 30)
        out = one_packet(12, 'flat', 20, 200e3, 400 + t, 6000 + t);
        x = out.y*10^(level/20)/sqrt(out.truth.sigPower);
        res = receiver_fixed(agc(x, agc_config()), rx_config(), ofdm_params(), fx);
        verifyTrue(testCase, error_free(res, out), ...
            sprintf('%d dBFS, trial %d: %s', level, t, res.status));
    end
end
end

function test_reported_cfo_is_the_applied_one(testCase)
% cfoCoarse and cfoTotal are "the frequencies the NCO really applies". The
% phase of yCoarse / yFine against the converter samples (same rounding as the
% ADC, computed here) is fitted by a line; its slope must give the reported
% frequency within one phase step fs/2^24 = 1.19 Hz, and both must be multiples
% of that step.
fs = 20e6;
step = fs/2^24;
s = stream(7);
for t = 1:pick(6, 30)
    cfo = (2*rand(s) - 1)*550e3;
    out = one_packet(6, 'flat', 30, cfo, 100, 7000 + t);
    fx = wide();
    res = receiver_fixed(out.y, rx_config(), ofdm_params(), fx);
    assertNotEmpty(testCase, res.cfoTotal);
    v = out.y*fx.inputGain*2048;
    xq = min(max(floor(real(v) + 0.5), -2048), 2047) + ...
        1i*min(max(floor(imag(v) + 0.5), -2048), 2047);
    pairs = {res.cfoCoarse, res.yCoarse; res.cfoTotal, res.yFine};
    for k = 1:2
        f = pairs{k,1};
        y = pairs{k,2};
        id = sprintf('CFO %.0f Hz, output %d', cfo, k);
        verifyEqual(testCase, f/step, round(f/step), 'AbsTol', 1e-6, id);
        assertSize(testCase, y, size(xq), id);
        use = find(abs(xq) >= 0.05*2048);
        n = use - 1;
        r = angle(y(use).*conj(xq(use)).*exp(2i*pi*f*n/fs));
        w = abs(xq(use)).^2;
        A = [ones(size(n)) n];
        coef = (A.'*(w.*A)) \ (A.'*(w.*r));
        verifyLessThanOrEqual(testCase, abs(coef(2)*fs/(2*pi)), step, id);
        % No sample may be further off than table truncation and rounding.
        verifyLessThan(testCase, max(abs(r)), 0.01, id);
    end
end
end

% ---------- helpers ----------

function out = one_packet(mbps, channel, snrDb, cfoHz, nBefore, seed)
sim = struct('mbps', mbps, 'lengthOctets', 100, 'channel', channel, ...
    'snrDb', snrDb, 'cfoHz', cfoHz, 'nBefore', nBefore, 'nAfter', 100, 'seed', seed);
out = simulate_link(sim, rx_config());
end

function res = run_fixed(x)
res = receiver_fixed(x, rx_config(), ofdm_params(), fixed_config());
end

function ok = error_free(res, out)
ok = strcmp(res.status, 'ok') && numel(res.psduBits) == numel(out.info.psduBits) ...
    && all(res.psduBits == out.info.psduBits);
end

function verify_same_sync(testCase, res, out, cfoBound, startTol, id)
% The LTF start is identical. The SIGNAL start may differ by startTol samples:
% 0 with the 12/12/16 words, 1 with the default words, because the CP metric uses
% one symbol and coarser words can move its peak by a sample. With 12/12/16, 1 is
% also allowed on a tie (the floating-point metric differs by less than the u17.16
% step 2^-16, as in some clean packets): rounding then picks. It is never more
% than the back-off after the LTF timing (LTF start + 128), so the FFT window
% stays in the CP.
ref = out.res;
verifyEqual(testCase, res.status, ref.status, id);
if ~strcmp(ref.status, 'ok') || ~strcmp(res.status, 'ok')
    return;
end
cfg = rx_config();
verifyEqual(testCase, res.ltf.ltf1Start, ref.ltf.ltf1Start, id);
nominal = ref.ltf.ltf1Start + 128;
if startTol == 0 && res.signalStart ~= ref.signalStart
    m = ref.cp.metric(ismember(ref.cp.offsets, [res.signalStart ref.signalStart] - nominal));
    startTol = double(numel(m) == 2 && abs(diff(m)) < 2^-16);
end
verifyEqual(testCase, res.signalStart, ref.signalStart, 'AbsTol', startTol, id);
verifyLessThanOrEqual(testCase, res.signalStart - (res.ltf.ltf1Start + 128), ...
    cfg.backoff, id);
verifyEqual(testCase, res.cfoTotal, ref.cfoTotal, 'AbsTol', cfoBound, id);
if res.signalStart ~= ref.signalStart
    fprintf('SIGNAL start differs by %+d: %s\n', res.signalStart - ref.signalStart, id);
end
end

function verify_wide_sync(testCase, out, id)
% 12/12/16 words: identical starts, CFO difference within 100 Hz, no errors.
res = receiver_fixed(out.y, rx_config(), ofdm_params(), wide());
verify_same_sync(testCase, res, out, 100, 0, ['12/12/16 ' id]);
verifyTrue(testCase, error_free(res, out), ['12/12/16 ' id]);
end

function fx = wide()
% The 12/12/16 word lengths the limits and hand values assume (not the defaults).
fx = fixed_config();
fx.inputBits = 12;
fx.ncoAmpBits = 12;
fx.cordicIter = 16;
end

function n = count_clips(x, fx)
% I and Q values that round outside the B-bit converter range.
half = 2^(fx.inputBits - 1);
v = floor([real(x); imag(x)]*fx.inputGain*half + 0.5);
n = sum(v > half - 1 | v < -half);
end

function verify_nominal_overflow(testCase, res, x, id)
% At the nominal level nothing saturates except a rare packet peak beyond full
% scale at the converter, counted here independently.
clips = count_clips(x, fixed_config());
verifyLessThanOrEqual(testCase, clips, 2, id);
verifyEqual(testCase, res.overflow.input, clips, id);
verifyEqual(testCase, res.overflowCount, clips, id);
end

function verify_fields(testCase, res, ref)
% All fields of receiver, plus the overflow counts.
verifyEmpty(testCase, setdiff(fieldnames(ref), fieldnames(res)));
assertTrue(testCase, isfield(res, 'overflow') && isfield(res, 'overflowCount'));
names = {'input', 'stfCorr', 'stfEnergy', 'cfoSum', 'ncoCoarse', 'ltfCorr', ...
    'ltfEnergy', 'fineCorr', 'fineEnergy', 'ncoFine', 'cpSum'};
verifyEmpty(testCase, setdiff(names, fieldnames(res.overflow)));
verifySize(testCase, res.overflowCount, [1 1]);
verifyEqual(testCase, res.overflowCount, sum(cell2mat(struct2cell(res.overflow))));
end

function s = stream(seed)
s = RandStream('mt19937ar', 'Seed', seed);
end

function v = pick(quickValue, fullValue)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    v = fullValue;
else
    v = quickValue;
end
end
