function tests = test_equalizer
tests = functiontests(localfunctions);
end

function test_zf_and_mmse_formulas_with_zero_and_deep_null(testCase)
p = ofdm_params();
H = make_handmade_H();
noiseVar = 0.15;
stream = RandStream('mt19937ar', 'Seed', 7);
Y = randn(stream, 64, 3) + 1j * randn(stream, 64, 3);

zeroBin = find(H == 0);
nonzeroBins = setdiff((1:64)', zeroBin);
deepBin = 2;

methods = {'zf', 'mmse'};
for m = 1:numel(methods)
    method = methods{m};
    [X, g, v] = equalize_symbols(Y, H, noiseVar, method, p);

    verifySize(testCase, X, [64 3]);
    verifySize(testCase, g, [64 1]);
    verifySize(testCase, v, [64 1]);
    verifyTrue(testCase, all(isfinite(X(:))));

    if strcmp(method, 'zf')
        expectedX = Y ./ H;
        expectedG = ones(64, 1);
        expectedV = noiseVar ./ abs(H).^2;
    else
        W = conj(H) ./ (abs(H).^2 + noiseVar);
        expectedX = W .* Y;
        expectedG = abs(H).^2 ./ (abs(H).^2 + noiseVar);
        expectedV = expectedG .* (1 - expectedG);
    end

    verifyEqual(testCase, X(nonzeroBins, :), expectedX(nonzeroBins, :), ...
        'RelTol', 1e-11, 'AbsTol', 1e-11);
    verifyEqual(testCase, g(nonzeroBins), expectedG(nonzeroBins), ...
        'RelTol', 1e-11, 'AbsTol', 1e-18);
    verifyEqual(testCase, v(nonzeroBins), expectedV(nonzeroBins), ...
        'RelTol', 1e-11, 'AbsTol', 1e-18);

    verifyEqual(testCase, X(zeroBin, :), zeros(1, 3), 'AbsTol', 0);
    verifyEqual(testCase, g(zeroBin), 1, 'AbsTol', 0);
    verifyTrue(testCase, isinf(v(zeroBin)) && v(zeroBin) > 0);
    verifyTrue(testCase, all(isfinite(X(deepBin, :))));
end
end

function test_noise_var_zero_works(testCase)
p = ofdm_params();
H = make_handmade_H();
stream = RandStream('mt19937ar', 'Seed', 8);
Y = randn(stream, 64, 3) + 1j * randn(stream, 64, 3);

zeroBin = find(H == 0);
nonzeroBins = setdiff((1:64)', zeroBin);
methods = {'zf', 'mmse'};

for m = 1:numel(methods)
    method = methods{m};
    [X, g, v] = equalize_symbols(Y, H, 0, method, p);

    verifyTrue(testCase, all(isfinite(X(:))));
    verifyEqual(testCase, X(nonzeroBins, :), Y(nonzeroBins, :) ./ H(nonzeroBins), ...
        'RelTol', 1e-11, 'AbsTol', 1e-11);
    verifyEqual(testCase, g(nonzeroBins), ones(numel(nonzeroBins), 1), ...
        'AbsTol', 1e-12);
    verifyEqual(testCase, v(nonzeroBins), zeros(numel(nonzeroBins), 1), ...
        'AbsTol', 1e-14);

    verifyEqual(testCase, X(zeroBin, :), zeros(1, 3), 'AbsTol', 0);
    verifyEqual(testCase, g(zeroBin), 1, 'AbsTol', 0);
    verifyTrue(testCase, isinf(v(zeroBin)) && v(zeroBin) > 0);
end
end

function test_measured_g_and_v_match_simulation(testCase)
p = ofdm_params();
H = make_handmade_H();
simBins = find(abs(H) > 0.2);
noiseVar = 0.2;

if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    Nsim = 40000;
else
    Nsim = 8000;
end

stream = RandStream('mt19937ar', 'Seed', 909);
S = exp(1j * 2 * pi * rand(stream, 64, Nsim));
noise = sqrt(noiseVar / 2) * ...
    (randn(stream, 64, Nsim) + 1j * randn(stream, 64, Nsim));
Y = H .* S + noise;

methods = {'zf', 'mmse'};
for m = 1:numel(methods)
    method = methods{m};
    [X, ~, ~] = equalize_symbols(Y, H, noiseVar, method, p);

    if strcmp(method, 'zf')
        gExpected = ones(64, 1);
        vExpected = noiseVar ./ abs(H).^2;
    else
        gExpected = abs(H).^2 ./ (abs(H).^2 + noiseVar);
        vExpected = gExpected .* (1 - gExpected);
    end

    Xs = X(simBins, :);
    Ss = S(simBins, :);
    gs = gExpected(simBins);
    vs = vExpected(simBins);

    % With |S|=1 and circular complex noise of variance v, the sample mean
    % X*conj(S) has std sqrt(v/Nsim), and mean |X-gS|^2 has relative std
    % 1/sqrt(Nsim). Use 7-sigma limits (Rayleigh tail ~e^-24.5 for g).
    gMeasured = mean(Xs .* conj(Ss), 2);
    vMeasured = mean(abs(Xs - gs .* Ss).^2, 2);
    gTol = 7 * sqrt(vs / Nsim) + 1e-12;
    vTol = 7 * vs / sqrt(Nsim) + 1e-12;

    verifyTrue(testCase, all(abs(gMeasured - gs) <= gTol), ...
        sprintf('%s g simulation mismatch', method));
    verifyTrue(testCase, all(abs(vMeasured - vs) <= vTol), ...
        sprintf('%s v simulation mismatch', method));
end
end

function test_equalized_symbols_recover_transmitted_without_noise(testCase)
p = ofdm_params();
psduBits = octets_to_bits(mod((0:19)' * 29 + 7, 256));
[~, info] = tx_packet(psduBits, 36, [1 0 1 1 1 0 1]);
H = fft(channel_profiles('short'), 64);
H = H(:);
verifyTrue(testCase, all(H ~= 0));

Y = H .* info.grid;
methods = {'zf', 'mmse'};
for m = 1:numel(methods)
    [X, g, v] = equalize_symbols(Y, H, 0, methods{m}, p);
    verifyEqual(testCase, X, info.grid, 'RelTol', 1e-11, 'AbsTol', 1e-11);
    verifyEqual(testCase, X(p.dataBins, :), info.dataSyms, ...
        'RelTol', 1e-11, 'AbsTol', 1e-11);
    verifyEqual(testCase, g, ones(64, 1), 'AbsTol', 1e-12);
    verifyEqual(testCase, v, zeros(64, 1), 'AbsTol', 1e-14);
end

% With nonzero MMSE noise variance the model is X = g*S; dividing by g
% recovers the transmitted symbols exactly without noise.
[Xmmse, gmmse, ~] = equalize_symbols(Y, H, 0.25, 'mmse', p);
verifyEqual(testCase, Xmmse, gmmse .* info.grid, ...
    'RelTol', 1e-11, 'AbsTol', 1e-11);
verifyEqual(testCase, Xmmse(p.dataBins, :) ./ gmmse(p.dataBins), ...
    info.dataSyms, 'RelTol', 1e-11, 'AbsTol', 1e-11);
end

function test_pilot_tracking_phase_and_switch(testCase)
p = ofdm_params();
N = 4;
firstPilotIdx = 6;
theta = [0.2; -0.35; 0.8; -1.1];

stream = RandStream('mt19937ar', 'Seed', 321);
Xbase = zeros(64, N);
Xbase(p.dataBins, :) = randn(stream, 48, N) + 1j * randn(stream, 48, N);
for n = 1:N
    idx = mod(firstPilotIdx + (n - 1), 127) + 1;
    known = p.pilotVals(:) * p.pilotPolarity(idx);
    Xbase(p.pilotBins, n) = known;
end
X = Xbase .* exp(1j * theta.');
g = 0.5 + rand(stream, 64, 1);
v = 0.1 + rand(stream, 64, 1);

[X2, phi] = track_pilot_phase(X, g, v, firstPilotIdx, true, p);
verifySize(testCase, X2, [64 N]);
verifySize(testCase, phi, [1 N]);
verifyEqual(testCase, phi, theta.', 'AbsTol', 1e-10);
verifyEqual(testCase, X2, Xbase, 'RelTol', 1e-11, 'AbsTol', 1e-11);

[Xoff, phioff] = track_pilot_phase(X, g, v, firstPilotIdx, false, p);
verifyEqual(testCase, Xoff, X, 'AbsTol', 0);
verifySize(testCase, phioff, [1 N]);
verifyEqual(testCase, phioff, zeros(1, N), 'AbsTol', 0);

% v=0 must be handled without NaN/Inf and still remove the phase.
[Xzero, phizero] = track_pilot_phase(X, ones(64, 1), zeros(64, 1), ...
    firstPilotIdx, true, p);
verifyTrue(testCase, all(isfinite(Xzero(:))));
verifyTrue(testCase, all(isfinite(phizero)));
verifySize(testCase, phizero, [1 N]);
verifyEqual(testCase, phizero, theta.', 'AbsTol', 1e-10);
verifyEqual(testCase, Xzero, Xbase, 'RelTol', 1e-11, 'AbsTol', 1e-11);
end

function H = make_handmade_H()
idx = (1:64)';
H = (0.35 + 0.65 * abs(sin(idx * 0.37))) .* exp(1j * 2 * pi * idx / 19);
H(1) = 0;
H(2) = 1e-5;
H = complex(H);
end
