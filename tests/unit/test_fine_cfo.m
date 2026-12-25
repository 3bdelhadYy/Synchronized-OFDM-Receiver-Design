function tests = test_fine_cfo
%TEST_FINE_CFO Unit tests for LTF-based fine CFO estimation.
tests = functiontests(localfunctions);
end

function test_exact_offsets_inside_range(testCase)
p = ofdm_params();
ltf = tx_ltf(p);
dfs = [0, 50e3, -50e3, 150e3, -150e3];
for k = 1:numel(dfs)
    x = apply_cfo(ltf, dfs(k), p.fs);
    [est, Pltf] = estimate_fine_cfo(x, 33, p);
    verifyEqual(testCase, est, dfs(k), 'AbsTol', 1e-3);
    independentP = sum(x(97:160) .* conj(x(33:96)));
    verifyEqual(testCase, Pltf, independentP, 'RelTol', 1e-10, ...
        'AbsTol', 1e-9);
end
end

function test_wrap_beyond_half_range_and_bounds(testCase)
p = ofdm_params();
ltf = tx_ltf(p);
span = p.fs / 64;  % 312.5 kHz unambiguous interval, +-156.25 kHz
dfs = [180e3, -180e3, 220e3, -220e3, 300e3, -300e3];
for k = 1:numel(dfs)
    x = apply_cfo(ltf, dfs(k), p.fs);
    est = estimate_fine_cfo(x, 33, p);
    expected = dfs(k) - span * round(dfs(k) / span);
    verifyEqual(testCase, est, expected, 'AbsTol', 1e-3);
    verifyLessThanOrEqual(testCase, abs(est), p.fs / 128 + 1e-3);
end

% Starts where the 128-sample LTF pair is not fully available.
verifyTrue(testCase, isnan(estimate_fine_cfo(ltf, 0, p)));
verifyTrue(testCase, isnan(estimate_fine_cfo(ltf, 34, p)));
end

function test_awgn_rmse_matches_first_order_prediction(testCase)
p = ofdm_params();
ltf = tx_ltf(p);
x0 = ltf(33:160);  % two identical 64-sample LTF symbols
sigPower = mean(abs(x0).^2);
snrDb = 10;
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    nTrials = 400;
else
    nTrials = 100;
end
stream = RandStream('mt19937ar', 'Seed', 314159);
cfoTrue = zeros(nTrials, 1);
cfoEst = zeros(nTrials, 1);
for t = 1:nTrials
    cfoTrue(t) = 300e3 * (rand(stream) - 0.5);
    x = apply_cfo(x0, cfoTrue(t), p.fs);
    x = apply_awgn(x, snrDb, sigPower, stream);
    cfoEst(t) = estimate_fine_cfo(x, 1, p);
end
wrappedErr = mod(cfoEst - cfoTrue + p.fs / 128, p.fs / 64) - p.fs / 128;
rmse = sqrt(mean(wrappedErr.^2));

% First-order AWGN perturbation: each of the 64 lag products has
% quadrature noise power sigma^2*|s_n|^2, so phase variance is
% sigma^2/E_s = 1/(64*SNR).  Scaling by fs/(2*pi*64) gives this RMSE.
snrLin = 10^(snrDb / 10);
predictedRmse = (p.fs / (2 * pi * 64)) * sqrt(1 / (64 * snrLin));
fprintf('Fine CFO AWGN (%d dB): RMSE %.1f Hz, predicted %.1f Hz (%d trials)\n', ...
    snrDb, rmse, predictedRmse, nTrials);
% With nTrials >= 100 the sample RMSE has relative standard error
% ~1/sqrt(2*nTrials) <= 7%; 1.4x the prediction is >5 standard errors.
verifyLessThanOrEqual(testCase, rmse, 1.4 * predictedRmse);
end

function test_coarse_then_fine_reduces_error(testCase)
p = ofdm_params();
cfg = rx_config();
cfoTrue = 100e3;
snrDb = 10;
x0 = [tx_stf(p); tx_ltf(p)];
sigPower = mean(abs(x0).^2);
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    nTrials = 200;
else
    nTrials = 40;
end
stream = RandStream('mt19937ar', 'Seed', 271828);
errCoarse = NaN(nTrials, 1);
errFine = NaN(nTrials, 1);
nDetected = 0;
for t = 1:nTrials
    x = apply_cfo(x0, cfoTrue, p.fs);
    x = apply_awgn(x, snrDb, sigPower, stream);
    det = detect_packet(x, cfg, p);
    if ~det.found
        continue;
    end
    nDetected = nDetected + 1;
    coarse = estimate_coarse_cfo(det.P, det.cfoIdx, p);
    xc = correct_cfo(x, coarse, p.fs);
    fine = estimate_fine_cfo(xc, 193, p);
    errCoarse(t) = abs(cfoTrue - coarse);
    errFine(t) = abs(cfoTrue - (coarse + fine));
end
valid = isfinite(errCoarse) & isfinite(errFine);
meanCoarse = mean(errCoarse(valid));
meanFine = mean(errFine(valid));
fprintf('Coarse then fine (%d dB): mean |err| coarse %.1f Hz, fine %.1f Hz (%d trials, %d detected)\n', ...
    snrDb, meanCoarse, meanFine, nTrials, nDetected);
% At 10 dB the STF detector metric is far above its 0.3 threshold.
verifyGreaterThanOrEqual(testCase, nDetected / nTrials, 0.98);
% Coarse uses lag 16 of the STF while fine uses lag 64 of the LTF, so the
% frequency scaling is 4x smaller for fine; 0.95 is a conservative margin
% for the mean-absolute-error improvement.
verifyLessThan(testCase, meanFine, 0.95 * meanCoarse);
end
