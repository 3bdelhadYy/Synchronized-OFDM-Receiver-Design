function tests = test_demapper
tests = functiontests(localfunctions);
end

function test_signs_give_bits_for_every_constellation_point(testCase)
rates = [6 9 12 18 24 36 48 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    [C, labels] = reference_constellation(r);
    M = numel(C);
    syms = repmat(C.', 48, 1);
    g = ones(48, 1);
    v = 0.5 * ones(48, 1);

    llrVector = demap_symbols(syms, g, v, r);
    verifySize(testCase, llrVector, [r.Ncbps * M, 1]);
    llr = reshape(llrVector, r.Ncbps, M);

    for m = 1:M
        expectedBits = repmat(labels(m, :).', 48, 1);
        verifyTrue(testCase, all(llr(:, m) ~= 0));
        verifyTrue(testCase, all((llr(:, m) > 0) == (expectedBits == 0)), ...
            sprintf('rate %d point %d signs', rates(k), m));
    end
end
end

function test_llr_matches_exhaustive_maxlog(testCase)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    Nsym = 4;
else
    Nsym = 2;
end

rates = [6 9 12 18 24 36 48 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    stream = RandStream('mt19937ar', 'Seed', 500 + k);
    syms = 0.7 * (randn(stream, 48, Nsym) + 1j * randn(stream, 48, Nsym));
    g = 0.5 + rand(stream, 48, 1);
    v = 0.1 + 1.2 * rand(stream, 48, 1);

    actualVector = demap_symbols(syms, g, v, r);
    [C, labels] = reference_constellation(r);
    expected = reference_maxlog(syms, g, v, r, C, labels);

    verifySize(testCase, actualVector, [r.Ncbps * Nsym, 1]);
    actual = reshape(actualVector, r.Ncbps, Nsym);
    verifyEqual(testCase, actual, expected, ...
        'RelTol', 1e-10, 'AbsTol', 1e-9);
end
end

function test_zero_and_infinite_variance_stay_finite(testCase)
rates = [6 12 24 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    stream = RandStream('mt19937ar', 'Seed', 800 + k);
    syms = randn(stream, 48, 3) + 1j * randn(stream, 48, 3);
    g = 0.7 + rand(stream, 48, 1);

    llr0 = demap_symbols(syms, g, zeros(48, 1), r);
    verifySize(testCase, llr0, [r.Ncbps * 3, 1]);
    verifyTrue(testCase, all(isfinite(llr0)));

    llrInf = demap_symbols(syms, g, Inf(48, 1), r);
    verifySize(testCase, llrInf, [r.Ncbps * 3, 1]);
    verifyTrue(testCase, all(isfinite(llrInf)));
    verifyEqual(testCase, llrInf, zeros(r.Ncbps * 3, 1), 'AbsTol', 0);

    vMix = 0.5 * ones(48, 1);
    vMix(1:12) = 0;
    vMix(13:24) = Inf;
    llrMixVector = demap_symbols(syms, g, vMix, r);
    verifySize(testCase, llrMixVector, [r.Ncbps * 3, 1]);
    verifyTrue(testCase, all(isfinite(llrMixVector)));
    llrMix = reshape(llrMixVector, r.Ncbps, 3);

    rowsInf = [];
    for i = 13:24
        rowsInf = [rowsInf; (i - 1) * r.Nbpsc + (1:r.Nbpsc)']; %#ok<AGROW>
    end
    verifyEqual(testCase, llrMix(rowsInf, :), ...
        zeros(numel(rowsInf), 3), 'AbsTol', 0);
end
end

function test_g_normalization_scaling(testCase)
r = rate_params(24);
stream = RandStream('mt19937ar', 'Seed', 921);
S = randn(stream, 48, 3) + 1j * randn(stream, 48, 3);
g = 0.4 + 1.3 * rand(stream, 48, 1);
v = 0.15 + 0.7 * rand(stream, 48, 1);

llrBaseVector = demap_symbols(S, ones(48, 1), v, r);
verifySize(testCase, llrBaseVector, [r.Ncbps * 3, 1]);
llrScaledVector = demap_symbols(g .* S, g, v, r);
verifySize(testCase, llrScaledVector, [r.Ncbps * 3, 1]);
llrBase = reshape(llrBaseVector, r.Ncbps, 3);
llrScaled = reshape(llrScaledVector, r.Ncbps, 3);

% LLR(g*S,g,v) = g^2 * LLR(S,1,v), row by row over the 48 bins.
rowScale = repelem(g.^2, r.Nbpsc);
verifyEqual(testCase, llrScaled, rowScale .* llrBase, ...
    'RelTol', 1e-10, 'AbsTol', 1e-9);

llrNormalizedVector = demap_symbols(S, ones(48, 1), v ./ (g.^2), r);
verifySize(testCase, llrNormalizedVector, [r.Ncbps * 3, 1]);
llrNormalized = reshape(llrNormalizedVector, r.Ncbps, 3);
verifyEqual(testCase, llrScaled, llrNormalized, ...
    'RelTol', 1e-10, 'AbsTol', 1e-9);
end

function [C, labels] = reference_constellation(r)
M = 2^r.Nbpsc;
labels = zeros(M, r.Nbpsc);
C = zeros(M, 1);
for m = 1:M
    bits = zeros(r.Nbpsc, 1);
    for j = 0:r.Nbpsc - 1
        bits(j + 1) = mod(floor((m - 1) / 2^j), 2);
    end
    labels(m, :) = bits.';
    C(m) = reference_map(bits, r.modulation);
end
end

function sym = reference_map(bits, modulation)
v4 = [-3 -1 3 1];
v6 = [-7 -5 -1 -3 7 5 1 3];
switch modulation
    case 'BPSK'
        I = 2 * bits(1) - 1;
        Q = 0;
        Kmod = 1;
    case 'QPSK'
        I = 2 * bits(1) - 1;
        Q = 2 * bits(2) - 1;
        Kmod = 1 / sqrt(2);
    case '16QAM'
        I = v4(2 * bits(1) + bits(2) + 1);
        Q = v4(2 * bits(3) + bits(4) + 1);
        Kmod = 1 / sqrt(10);
    case '64QAM'
        I = v6(4 * bits(1) + 2 * bits(2) + bits(3) + 1);
        Q = v6(4 * bits(4) + 2 * bits(5) + bits(6) + 1);
        Kmod = 1 / sqrt(42);
    otherwise
        error('bad reference modulation');
end
sym = (I + 1j * Q) * Kmod;
end

function llr = reference_maxlog(syms, g, v, r, C, labels)
z = syms ./ g;
nvar = v ./ (g.^2);
nSym = size(syms, 2);
llr = zeros(r.Ncbps, nSym);
for i = 1:48
    for n = 1:nSym
        d = abs(z(i, n) - C).^2;
        for b = 1:r.Nbpsc
            d0 = min(d(labels(:, b) == 0));
            d1 = min(d(labels(:, b) == 1));
            llr((i - 1) * r.Nbpsc + b, n) = (d1 - d0) / nvar(i);
        end
    end
end
end
