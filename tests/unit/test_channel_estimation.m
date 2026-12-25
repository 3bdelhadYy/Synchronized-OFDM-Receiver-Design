function tests = test_channel_estimation
tests = functiontests(localfunctions);
end

function test_channel_profiles_and_backoff_phase(testCase)
p = ofdm_params();
psduBits = octets_to_bits(mod((0:9)' * 41 + 3, 256));
[x, ~] = tx_packet(psduBits, 6, [1 0 1 1 1 0 1]);

names = {'flat', 'short', 'medium', 'long'};
% Maximum valid back-off is Ncp-(channelLen-1): 16, 12, 8 and 1.
backoffs = {[0 5 16], [0 4 12], [0 3 8], [0 1]};
binIndex = (0:63)';

for k = 1:numel(names)
    h = channel_profiles(names{k});
    h = h(:);
    for b = backoffs{k}
        cfg = struct('h', h, 'nBefore', 3, 'nAfter', 5, ...
                     'cfoHz', 0, 'snrDb', Inf);
        [y, truth] = run_channel(x, cfg);
        [H, noiseVar, ok] = estimate_channel(y, truth.ltf1Start, b, p);

        verifyTrue(testCase, ok, sprintf('%s backoff %d', names{k}, b));
        verifySize(testCase, H, [64 1]);
        verifySize(testCase, noiseVar, [1 1]);

        expectedAll = fft(h, 64) .* exp(-1j * 2 * pi * binIndex * b / 64);
        unused = setdiff((1:64)', p.activeBins(:));
        verifyEqual(testCase, H(p.activeBins), expectedAll(p.activeBins), ...
            'AbsTol', 1e-10);
        verifyEqual(testCase, H(unused), zeros(numel(unused), 1), ...
            'AbsTol', 0);
        verifyEqual(testCase, noiseVar, 0, 'AbsTol', 1e-20);
    end
end
end

function test_noise_variance_and_h_mse_follow_theory(testCase)
p = ofdm_params();
psduBits = octets_to_bits((0:9)');
[x, ~] = tx_packet(psduBits, 6, [1 0 1 1 1 0 1]);
h = channel_profiles('medium');
h = h(:);

if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    nTrials = 400;
else
    nTrials = 50;
end

stream = RandStream('mt19937ar', 'Seed', 4242);
snrDb = 12;
cfg = struct('h', h, 'nBefore', 2, 'nAfter', 4, ...
             'cfoHz', 0, 'snrDb', snrDb, 'stream', stream);
expectedActive = fft(h, 64);

sumSq = 0;
nBins = 0;
noiseSum = 0;
nNoise = 0;
timeNoiseVar = [];

for t = 1:nTrials
    [y, truth] = run_channel(x, cfg);
    [H, noiseVar, ok] = estimate_channel(y, truth.ltf1Start, 0, p);
    verifyTrue(testCase, ok);
    verifySize(testCase, noiseVar, [1 1]);

    noiseSum = noiseSum + noiseVar;
    nNoise = nNoise + 1;

    err = H(p.activeBins) - expectedActive(p.activeBins);
    sumSq = sumSq + sum(abs(err).^2);
    nBins = nBins + numel(err);

    if isempty(timeNoiseVar)
        timeNoiseVar = truth.noiseVar;
    else
        verifyEqual(testCase, truth.noiseVar, timeNoiseVar, 'RelTol', 1e-12);
    end
end

% Each active FFT bin is an independent complex Gaussian with variance
% 64*timeNoiseVar. Averaging 52 bins over nTrials gives mean estimate with
% relative standard deviation 1/sqrt(52*nTrials) for both the noise
% variance and |H-hat-H|^2 (the latter is 32*timeNoiseVar, half as large
% because H averages two LTF symbols). A 5-sigma limit is used; for complex
% exponential power samples P(relative error > 5/sqrt(M)) is about 1e-6.
relTol = 5 / sqrt(52 * nTrials);
noiseEstimate = noiseSum / nNoise;
mseEstimate = sumSq / nBins;

verifyEqual(testCase, noiseEstimate, 64 * timeNoiseVar, 'RelTol', relTol);
verifyEqual(testCase, mseEstimate, 32 * timeNoiseVar, 'RelTol', relTol);
end
