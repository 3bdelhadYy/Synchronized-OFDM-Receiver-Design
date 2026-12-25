function tests = test_channel
tests = functiontests(localfunctions);
end

function test_apply_cfo_sign_and_first_sample(testCase)
x = (1:50)' / 50 + 1j * exp(1j * 2 * pi * (0:49)' / 23);
df = 250e3;
fs = 20e6;
n = (0:numel(x) - 1)';
expected = x .* exp(1j * 2 * pi * df * n / fs);
y = apply_cfo(x, df, fs);
verifySize(testCase, y, [50 1]);
verifyEqual(testCase, y, expected, 'AbsTol', 1e-12);
verifyEqual(testCase, y(1), x(1), 'AbsTol', 0);
verifyEqual(testCase, apply_cfo(x, 0, fs), x, 'AbsTol', 0);

% Negative frequency offset reverses the phase sign.
yNeg = apply_cfo(x, -df, fs);
expectedNeg = x .* exp(-1j * 2 * pi * df * n / fs);
verifyEqual(testCase, yNeg, expectedNeg, 'AbsTol', 1e-12);
end

function test_apply_timing_offset_adds_zeros(testCase)
x = [1 + 1j; -2; 3 - 4j; 5i];
y = apply_timing_offset(x, 2, 3);
expected = [0; 0; x; 0; 0; 0];
verifySize(testCase, y, [9 1]);
verifyEqual(testCase, y, expected, 'AbsTol', 0);

verifyEqual(testCase, apply_timing_offset(x, 0, 0), x, 'AbsTol', 0);
verifyEqual(testCase, apply_timing_offset(x, 0, 2), [x; 0; 0], 'AbsTol', 0);
verifyEqual(testCase, apply_timing_offset(x, 1, 0), [0; x], 'AbsTol', 0);
end

function test_apply_multipath_against_conv(testCase)
x = (1:32)' / 10 + 1j * cos((0:31)' / 4);
h = [0.8; -0.3 + 0.2j; 0.1i; -0.05];
y = apply_multipath(x, h);
expected = conv(x(:), h(:));
expected = expected(:);
verifySize(testCase, y, [numel(x) + numel(h) - 1, 1]);
verifyEqual(testCase, y, expected, 'AbsTol', 1e-12);
end

function test_channel_profiles_energy_and_delay_limits(testCase)
names = {'flat', 'short', 'medium', 'long', 'beyond_cp'};
maxDelay = [0 4 8 15 24];
for k = 1:numel(names)
    h = channel_profiles(names{k});
    verifyTrue(testCase, iscolumn(h));
    verifyTrue(testCase, size(h, 2) == 1);
    verifyEqual(testCase, sum(abs(h).^2), 1, 'AbsTol', 1e-12);
    verifyTrue(testCase, abs(h(1)) > 0);
    verifyEqual(testCase, numel(h), maxDelay(k) + 1);
    verifyTrue(testCase, abs(h(end)) > 0);
end

hBeyond = channel_profiles('beyond_cp');
delays = (0:numel(hBeyond) - 1)';
tailEnergy = sum(abs(hBeyond(delays > 16)).^2);
% At least 15% of the total tap energy must lie beyond delay 16.
verifyGreaterThanOrEqual(testCase, tailEnergy, 0.15);
end

function test_channel_profiles_spectral_limits(testCase)
names = {'flat', 'short', 'medium', 'long'};
activeK = [-26:-1, 1:26]';
for k = 1:numel(names)
    h = channel_profiles(names{k});
    d = (0:numel(h) - 1)';
    H = exp(-1j * 2 * pi * (activeK * d') / 64) * h(:);
    power = abs(H).^2;
    meanPower = mean(power);
    minPower = min(power);
    % No null deeper than 20 dB below mean active-subcarrier power.
    verifyGreaterThanOrEqual(testCase, minPower, 0.01 * meanPower - 1e-12);
end
end

function test_awgn_power_iq_split_and_measured_snr(testCase)
N = 100000;
sigPower = 1.5;
snrDb = 10;
x = sqrt(sigPower) * exp(1j * 2 * pi * (0:N - 1)' / 37);
stream = RandStream('mt19937ar', 'Seed', 42);
[y, noiseVar] = apply_awgn(x, snrDb, sigPower, stream);

expectedVar = sigPower / 10^(snrDb / 10);
verifySize(testCase, y, [N 1]);
verifyEqual(testCase, noiseVar, expectedVar, 'RelTol', 1e-12);

noise = y - x;
measVar = mean(abs(noise).^2);
% N=1e5 gives ~0.3% relative standard error for the variance estimate; 5%
% is over 15 standard errors.
verifyEqual(testCase, measVar, expectedVar, 'RelTol', 0.05);

varI = mean(real(noise).^2);
varQ = mean(imag(noise).^2);
% Each quadrature variance has ~0.45% relative standard error; 5% is >10 SE.
verifyEqual(testCase, varI, expectedVar / 2, 'RelTol', 0.05);
verifyEqual(testCase, varQ, expectedVar / 2, 'RelTol', 0.05);

measSnr = 10 * log10(mean(abs(x).^2) / measVar);
verifyEqual(testCase, measSnr, snrDb, 'AbsTol', 0.5);
end

function test_awgn_inf_snr_and_repeatability(testCase)
x = (1:128)' / 128 + 1j * cos((0:127)' / 9);
[yInf, nvInf] = apply_awgn(x, Inf, 2);
verifySize(testCase, yInf, size(x));
verifyEqual(testCase, yInf, x, 'AbsTol', 0);
verifyEqual(testCase, nvInf, 0, 'AbsTol', 0);

s1 = RandStream('mt19937ar', 'Seed', 12345);
s2 = RandStream('mt19937ar', 'Seed', 12345);
[y1, nv1] = apply_awgn(x, 7, 1.2, s1);
[y2, nv2] = apply_awgn(x, 7, 1.2, s2);
verifyEqual(testCase, nv1, 1.2 / 10^(7 / 10), 'RelTol', 1e-12);
verifyEqual(testCase, nv2, nv1, 'AbsTol', 0);
verifyEqual(testCase, y1, y2, 'AbsTol', 0);
end

function test_run_channel_order_and_truth_fields(testCase)
x = (1:160)' / 100 + 1j * cos((0:159)' / 7) / 100;
h = [0.6 + 0.2j; -0.3j; 0.1 - 0.1j];
nBefore = 3;
nAfter = 5;
cfoHz = 1.2e6;
fs = 20e6;
cfg = struct('h', h, 'nBefore', nBefore, 'nAfter', nAfter, ...
             'cfoHz', cfoHz, 'snrDb', Inf, 'fs', fs);
[y, truth] = run_channel(x, cfg);

mult = conv(x(:), h(:));
padded = [zeros(nBefore, 1); mult; zeros(nAfter, 1)];
n = (0:numel(padded) - 1)';
expected = padded .* exp(1j * 2 * pi * cfoHz * n / fs);
verifySize(testCase, y, [numel(expected) 1]);
verifyEqual(testCase, y, expected, 'AbsTol', 1e-10);

packetStart = nBefore + 1;
verifyEqual(testCase, truth.packetStart, packetStart);
verifyEqual(testCase, truth.ltf1Start, packetStart + 192);
verifyEqual(testCase, truth.signalStart, packetStart + 320);
verifyEqual(testCase, truth.dataStart, packetStart + 400);
verifyEqual(testCase, truth.cfoHz, cfoHz);
verifyEqual(testCase, truth.snrDb, Inf);
verifyEqual(testCase, truth.noiseVar, 0);
verifyEqual(testCase, truth.sigPower, mean(abs(mult(1:numel(x))).^2), ...
    'AbsTol', 1e-14);
verifyEqual(testCase, truth.h, h, 'AbsTol', 1e-15);
verifySize(testCase, truth.h, [numel(h) 1]);

% Defaults: h=1, no offsets, no CFO, infinite SNR.
[y0, t0] = run_channel(x, struct());
verifyEqual(testCase, y0, x, 'AbsTol', 1e-15);
verifyEqual(testCase, t0.packetStart, 1);
verifyEqual(testCase, t0.ltf1Start, 193);
verifyEqual(testCase, t0.signalStart, 321);
verifyEqual(testCase, t0.dataStart, 401);
verifyEqual(testCase, t0.cfoHz, 0);
verifyEqual(testCase, t0.snrDb, Inf);
verifyEqual(testCase, t0.noiseVar, 0);
verifyEqual(testCase, t0.sigPower, mean(abs(x).^2), 'AbsTol', 1e-14);
verifyEqual(testCase, t0.h, 1);
end

function test_run_channel_padding_does_not_change_noise_variance(testCase)
x = (1:128)' / 128 + 1j * sin((0:127)' / 5) / 128;
h = [0.8; 0.3j; -0.2];
snrDb = 8;
cfg0 = struct('h', h, 'nBefore', 0, 'nAfter', 0, ...
              'cfoHz', 0, 'snrDb', snrDb);
cfgPad = struct('h', h, 'nBefore', 7, 'nAfter', 11, ...
                'cfoHz', 0, 'snrDb', snrDb);
[y0, t0] = run_channel(x, cfg0);
[y1, t1] = run_channel(x, cfgPad);

% Contract: mean power over the first length(x) samples of multipath output.
mult = conv(x(:), h(:));
expectedSig = mean(abs(mult(1:numel(x))).^2);
expectedVar = expectedSig / 10^(snrDb / 10);

verifyEqual(testCase, t0.sigPower, expectedSig, 'AbsTol', 1e-14);
verifyEqual(testCase, t1.sigPower, expectedSig, 'AbsTol', 1e-14);
verifyEqual(testCase, t0.noiseVar, expectedVar, 'RelTol', 1e-12);
verifyEqual(testCase, t1.noiseVar, expectedVar, 'RelTol', 1e-12);
verifyEqual(testCase, t1.noiseVar, t0.noiseVar, 'RelTol', 1e-12);
verifyEqual(testCase, numel(y1), numel(y0) + 7 + 11);
end
