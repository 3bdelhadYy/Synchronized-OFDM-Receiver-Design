function tests = test_coarse_cfo
tests = functiontests(localfunctions);
end

function test_coarse_cfo_known_offsets_and_wrap(testCase)
p = ofdm_params();
cfg = rx_config();
fs = p.fs;
stf = tx_stf(p);
lead = zeros(25, 1);
trail = zeros(20, 1);
% Every window for these starts lies inside the STF (STF starts at 26).
idx = numel(lead) + (10:50);
dfs = [0, 200e3, -200e3, 600e3, -600e3, 700e3];
expected = [0, 200e3, -200e3, 600e3, -600e3, -550e3];

for k = 1:numel(dfs)
    x0 = [lead; stf; trail];
    x = apply_cfo(x0, dfs(k), fs);
    [P, ~, ~, ~] = stf_metric(x, cfg.stfL, 16);
    estVec = estimate_coarse_cfo(P, idx, p);
    estScalar = estimate_coarse_cfo(P, idx(1), p);
    fprintf('Coarse CFO: true %+8.1f kHz -> estimate %+11.4f kHz\n', ...
        dfs(k) / 1e3, estVec / 1e3);
    verifyEqual(testCase, estVec, expected(k), 'AbsTol', 5);
    verifyEqual(testCase, estScalar, expected(k), 'AbsTol', 5);

    % The detector should also find this clean packet; its cfoIdx subset
    % must carry the same phase information.
    det = detect_packet(x, cfg, p);
    verifyTrue(testCase, det.found);
    estDet = estimate_coarse_cfo(det.P, det.cfoIdx, p);
    verifyEqual(testCase, estDet, expected(k), 'AbsTol', 5);
end

% Empty index list gives NaN by contract.
nanEst = estimate_coarse_cfo(P, [], p);
verifyTrue(testCase, isnan(nanEst));
end

function test_coarse_cfo_rmse_falls_with_snr(testCase)
p = ofdm_params();
cfg = rx_config();
df = 200e3;
idx = 11:51;
stream = RandStream('mt19937ar', 'Seed', 505);
if is_full_mode()
    trials = 200;
else
    trials = 20;
end
snrs = [20, 10, 0];
rmse = zeros(size(snrs));
for k = 1:numel(snrs)
    errs = zeros(trials, 1);
    for t = 1:trials
        y = run_channel(tx_stf(p), struct('cfoHz', df, 'snrDb', snrs(k), ...
                                           'stream', stream));
        P = stf_metric(y, cfg.stfL, 16);
        est = estimate_coarse_cfo(P, idx, p);
        errs(t) = est - df;
    end
    rmse(k) = sqrt(mean(errs.^2));
    fprintf('Coarse CFO RMSE: SNR %+2d dB, %d trials -> %.1f Hz\n', ...
        snrs(k), trials, rmse(k));
    verifyTrue(testCase, all(isfinite(errs)));
end
% CRLB-like phase-noise scaling: RMSE ~ fs/(2*pi*16)*sqrt(1/(L*SNR))
% -> about 2.5, 7.9, 25 kHz at 20, 10, 0 dB. A 10 dB step changes the
% standard deviation by sqrt(10)=3.16; with >=20 trials the RMS estimate
% has ~16% relative standard error, so strict ordering is safe.
verifyLessThan(testCase, rmse(1), rmse(2));
verifyLessThan(testCase, rmse(2), rmse(3));
end

function test_coarse_cfo_compensation_residual(testCase)
p = ofdm_params();
fs = p.fs;
cfg = rx_config();
idx = 11:51;

% Noiseless case: the estimated shift is removed to numerical precision.
df = 350e3;
y = run_channel(tx_stf(p), struct('cfoHz', df, 'snrDb', Inf));
P = stf_metric(y, cfg.stfL, 16);
dfEst = estimate_coarse_cfo(P, idx, p);
comp = correct_cfo(y, dfEst, fs);
Pc = stf_metric(comp, cfg.stfL, 16);
residual = estimate_coarse_cfo(Pc, idx, p);
fprintf('Noiseless CFO compensation residual: %.3g Hz\n', residual);
verifyEqual(testCase, residual, 0, 'AbsTol', 1);

% Noisy case: residual RMS must be far below the original CFO.
% Expected residual std at 20 dB is ~2.5 kHz (see scaling above); allowing
% 5% of 250 kHz (12.5 kHz, about 5 standard deviations) is a safe limit.
dfN = 250e3;
stream = RandStream('mt19937ar', 'Seed', 606);
if is_full_mode()
    trials = 100;
else
    trials = 20;
end
res = zeros(trials, 1);
for t = 1:trials
    yN = run_channel(tx_stf(p), struct('cfoHz', dfN, 'snrDb', 20, ...
                                       'stream', stream));
    PN = stf_metric(yN, cfg.stfL, 16);
    est = estimate_coarse_cfo(PN, idx, p);
    res(t) = dfN - est;
end
rmsRes = sqrt(mean(res.^2));
fprintf('20 dB CFO true residual RMS: %.1f Hz (original %.0f Hz)\n', ...
    rmsRes, dfN);
verifyGreaterThan(testCase, rmsRes, 0);
verifyLessThan(testCase, rmsRes, 0.05 * dfN);
end

function test_correct_cfo_sign_and_undoes_apply_cfo(testCase)
fs = 20e6;
df = 200e3;
stream = RandStream('mt19937ar', 'Seed', 707);
x = randn(stream, 100, 1) + 1j * randn(stream, 100, 1);
n = (0:numel(x) - 1)';

% correct_cfo uses exp(-j 2*pi*df*n/fs) and leaves sample 1 unchanged.
z = correct_cfo(x, df, fs);
expected = x .* exp(-1j * 2 * pi * df * n / fs);
verifySize(testCase, z, size(x));
verifyEqual(testCase, z, expected, 'AbsTol', 1e-12);
verifyEqual(testCase, z(1), x(1), 'AbsTol', 0);
verifyEqual(testCase, correct_cfo(x, 0, fs), x, 'AbsTol', 0);

% It must undo apply_cfo on the same signal.
y = apply_cfo(x, df, fs);
back = correct_cfo(y, df, fs);
verifyEqual(testCase, back, x, 'AbsTol', 1e-10);
verifyEqual(testCase, correct_cfo(x, df, fs), apply_cfo(x, -df, fs), ...
    'AbsTol', 1e-12);
end

function tf = is_full_mode()
tf = strcmpi(getenv('OFDM_TEST_MODE'), 'full');
end
