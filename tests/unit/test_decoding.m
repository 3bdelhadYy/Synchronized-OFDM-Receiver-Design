function tests = test_decoding
tests = functiontests(localfunctions);
end

function test_deinterleave_matches_index_arithmetic(testCase)
rates = [6 9 12 18 24 36 48 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    n = 2 * r.Ncbps;
    inVals = sin((1:n)' * 0.31) + 0.2 * cos((1:n)' * 0.17);

    actual = deinterleave_bits(inVals, r);
    expected = reference_deinterleave(inVals, r.Nbpsc, r.Ncbps);
    verifySize(testCase, actual, [n 1]);
    verifyEqual(testCase, actual, expected, 'AbsTol', 0);

    verifyEqual(testCase, deinterleave_bits(interleave_bits(inVals, r), r), ...
        inVals, 'AbsTol', 0);
end
end

function test_depuncture_matches_index_arithmetic(testCase)
rates = [6 9 12 18 24 36 48 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    nIn = 2 * r.Ncbps;
    inVals = sin((1:nIn)' * 0.29) + 0.2 * cos((1:nIn)' * 0.13);

    actual = depuncture_bits(inVals, r);
    [expected, mask] = reference_depuncture(inVals, r.codeRate);
    verifySize(testCase, actual, [numel(expected), 1]);
    verifyEqual(testCase, actual, expected, 'AbsTol', 0);
    verifyTrue(testCase, all(actual(~mask) == 0));
    verifyEqual(testCase, actual(mask), inVals, 'AbsTol', 0);
end
end

function test_viterbi_corrects_known_errors_terminated_and_not(testCase)
stream = RandStream('mt19937ar', 'Seed', 31415);

% Terminated: tail zeros end the encoder in state zero.
msg1 = double(rand(stream, 60, 1) > 0.5);
in1 = [msg1; zeros(6, 1)];
coded1 = conv_encode(in1);
llr1 = 8 * (1 - 2 * coded1);
err1 = [7; 26; 71];
llr1(err1) = -llr1(err1);
dec1 = viterbi_decode(llr1, true);
verifySize(testCase, dec1, [numel(in1) 1]);
verifyEqual(testCase, dec1, in1);

% Unterminated: no tail, truncated traceback.
msg2 = double(rand(stream, 120, 1) > 0.5);
coded2 = conv_encode(msg2);
llr2 = 8 * (1 - 2 * coded2);
err2 = [9; 37; 83; 121];
llr2(err2) = -llr2(err2);
dec2 = viterbi_decode(llr2, false);
verifySize(testCase, dec2, [numel(msg2) 1]);
verifyEqual(testCase, dec2, msg2);

% Long punctured words with neutral zero LLR at removed positions need a
% traceback long enough for the punctured code.
codeRates = {'2/3', '3/4'};
for k = 1:numel(codeRates)
    msg3 = double(rand(stream, 600, 1) > 0.5);
    in3 = [msg3; zeros(6, 1)];
    coded3 = conv_encode(in3);
    mask = reference_puncture_mask(numel(coded3), codeRates{k});
    llr3 = zeros(numel(coded3), 1);
    keep = find(mask);
    llr3(keep) = 8 * (1 - 2 * coded3(keep));
    err3 = keep([17; 143; 311]);
    llr3(err3) = -llr3(err3);
    dec3 = viterbi_decode(llr3, true);
    verifySize(testCase, dec3, [numel(in3) 1]);
    verifyEqual(testCase, dec3, in3);
end
end

function test_signal_decoding_all_rates_and_lengths(testCase)
p = ofdm_params();
rates = [6 9 12 18 24 36 48 54];
lengths = [1 100 4095];
for a = 1:numel(rates)
    for b = 1:numel(lengths)
        mbps = rates(a);
        L = lengths(b);
        [~, bits, syms] = tx_signal_field(mbps, L, p);
        g48 = ones(48, 1);
        v48 = 0.4 * ones(48, 1);
        s = decode_signal(syms(:), g48, v48, p);

        verifyTrue(testCase, s.ok);
        verifyEqual(testCase, s.mbps, mbps);
        verifyEqual(testCase, s.lengthOctets, L);
        r = rate_params(mbps);
        expectedNsym = ceil((16 + 8 * L + 6) / r.Ndbps);
        verifyEqual(testCase, s.Nsym, expectedNsym);
        verifySize(testCase, s.bits, [24 1]);
        verifyEqual(testCase, s.bits, bits);
    end
end
end

function test_signal_rejects_bad_fields(testCase)
p = ofdm_params();
[~, goodBits, ~] = tx_signal_field(36, 10, p);
g48 = ones(48, 1);
v48 = 0.4 * ones(48, 1);

% Corrupted parity bit (index 18 of 24).
bad = goodBits;
bad(18) = 1 - bad(18);
s = decode_signal(make_signal_symbols(bad), g48, v48, p);
verifyFalse(testCase, s.ok);

% Invalid RATE 0000, with parity recomputed to keep it even.
bad = goodBits;
bad(1:4) = [0; 0; 0; 0];
bad(18) = mod(sum(bad(1:17)), 2);
s = decode_signal(make_signal_symbols(bad), g48, v48, p);
verifyFalse(testCase, s.ok);

% LENGTH must be at least 1.
bad = goodBits;
bad(6:17) = 0;
bad(18) = mod(sum(bad(1:17)), 2);
s = decode_signal(make_signal_symbols(bad), g48, v48, p);
verifyFalse(testCase, s.ok);
end

function test_descrambler_recovers_seeds_and_rejects_zero_state(testCase)
seeds = [1 0 1 1 1 0 1;
         1 1 1 1 1 1 1;
         0 1 0 1 1 0 0;
         0 0 1 0 1 0 1;
         1 1 0 0 1 0 1];
dataBits = [zeros(7, 1); mod((0:199)' * 13 + floor((0:199)' / 7), 2)];

for k = 1:size(seeds, 1)
    seed = seeds(k, :);
    scrambled = scramble_bits(dataBits, seed);
    [bits, recovered, ok] = descramble_data(scrambled);
    verifyTrue(testCase, ok);
    verifyEqual(testCase, bits, dataBits);
    verifySize(testCase, recovered, [1 7]);
    verifyEqual(testCase, recovered, seed);
end

seedZero = zeros(1, 7);
scrambledZero = scramble_bits(dataBits, seedZero);
[~, ~, okZero] = descramble_data(scrambledZero);
verifyFalse(testCase, okZero);
end

function test_decode_data_all_rates_with_much_padding(testCase)
rates = [6 9 12 18 24 36 48 54];
% Each length was chosen so the last OFDM symbol is mostly padding:
% 18, 34, 42, 66, 90, 138, 186 and 210 pad bits respectively.
lengths = [7 11 4 7 10 16 22 25];
seeds = [1 0 1 1 1 0 1;
         1 1 1 1 1 1 1;
         0 1 0 1 1 0 0;
         1 0 1 1 1 0 1;
         0 0 1 0 1 0 1;
         1 1 0 0 1 0 1;
         1 0 1 0 1 1 0;
         0 1 1 1 0 1 1];
g48 = ones(48, 1);
v48 = 0.35 * ones(48, 1);

for k = 1:numel(rates)
    mbps = rates(k);
    L = lengths(k);
    r = rate_params(mbps);
    octets = mod((0:L - 1)' * 73 + 19, 256);
    octets(end) = 170;
    if L > 1
        octets(end - 1) = 85;
    end
    psduBits = octets_to_bits(octets);
    seed = seeds(k, :);

    [~, info] = tx_packet(psduBits, mbps, seed);
    Npad = info.Nsym * r.Ndbps - (16 + 8 * L + 6);
    verifyGreaterThanOrEqual(testCase, Npad, 0.7 * r.Ndbps);

    d = decode_data(info.dataSyms, g48, v48, mbps, L);
    verifyTrue(testCase, d.ok);
    verifySize(testCase, d.psduBits, [8 * L 1]);
    verifyEqual(testCase, d.psduBits, psduBits);
    verifySize(testCase, d.seed, [1 7]);
    verifyEqual(testCase, d.seed, seed);
    verifyTrue(testCase, isfield(d, 'llr'));
    verifyTrue(testCase, all(isfinite(d.llr(:))));
end
end

function test_decode_data_rejects_zero_scrambler_seed(testCase)
mbps = 24;
L = 10;
octets = mod((0:L - 1)' * 53 + 3, 256);
psduBits = octets_to_bits(octets);
X = make_data_symbols(psduBits, mbps, zeros(1, 7));
d = decode_data(X, ones(48, 1), 0.35 * ones(48, 1), mbps, L);
verifyFalse(testCase, d.ok);
end

function test_decode_data_padding_under_noise_matches_reference(testCase)
% The trellis ends in state zero after the six tail bits, not after the scrambled
% pad bits. The reference decodes only up to the tail with full-length traceback
% (maximum likelihood). L = 8 leaves 10 pad bits, where a wrong end state reaches
% the PSDU even at high SNR; L = 10 leaves 90.
mbps = 24;
r = rate_params(mbps);
% The all-ones seed is far from the zero state, so noise in the first seven
% decoded bits will not accidentally trigger the zero-seed rejection.
seed = ones(1, 7);

if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    nPackets = 500;
else
    nPackets = 100;
end

lengths = [8 10];
padBits = [10 90];
g48 = ones(48, 1);
stream = RandStream('mt19937ar', 'Seed', 20261224);
% 10 dB: the reference is right in every packet, so the module must be too.
% 5 dB: the module (traceback 96) may differ from the reference in single
% packets, so only its packet error count is limited: at most 5 % of the packets
% above the reference (measured difference below 1 %).
for snrDb = [10 5]
    noiseVar = 10^(-snrDb / 10);
    v48 = noiseVar * ones(48, 1);
    for k = 1:numel(lengths)
        L = lengths(k);
        moduleErrors = 0;
        refErrors = 0;
        for p = 1:nPackets
            octets = mod((0:L - 1)' * (73 + p) + 19 + 3 * p, 256);
            octets(end) = 170;
            octets(end - 1) = 85;
            psduBits = octets_to_bits(octets);
            [~, info] = tx_packet(psduBits, mbps, seed);
            verifyEqual(testCase, info.Nsym * r.Ndbps - (16 + 8 * L + 6), padBits(k));

            noise = sqrt(noiseVar / 2) * ...
                (randn(stream, size(info.dataSyms)) + ...
                 1j * randn(stream, size(info.dataSyms)));
            X = info.dataSyms + noise;

            d = decode_data(X, g48, v48, mbps, L);
            refBits = reference_decode_data(X, g48, v48, mbps, L);
            verifySize(testCase, d.psduBits, [8 * L 1]);
            moduleErrors = moduleErrors + ~isequal(d.psduBits, psduBits);
            refErrors = refErrors + ~isequal(refBits, psduBits);
            if snrDb == 10
                verifyTrue(testCase, d.ok, sprintf('packet %d not ok', p));
                verifyEqual(testCase, refBits, psduBits, ...
                    sprintf('L %d, packet %d: reference wrong', L, p));
                verifyEqual(testCase, d.psduBits, refBits, ...
                    sprintf('L %d, packet %d differs from reference', L, p));
            end
        end
        if snrDb == 5
            % The comparison means nothing unless the noise causes errors.
            verifyGreaterThan(testCase, refErrors, 0);
            verifyLessThanOrEqual(testCase, moduleErrors, ...
                refErrors + ceil(0.05 * nPackets), sprintf( ...
                'L %d at 5 dB: module %d, reference %d packet errors', ...
                L, moduleErrors, refErrors));
        end
    end
end
end

% ---------- independent reference helpers used by the tests ----------

function out = reference_deinterleave(in, Nbpsc, Ncbps)
in = in(:);
nSym = numel(in) / Ncbps;
out = zeros(numel(in), 1);
s = max(Nbpsc / 2, 1);
for sym = 0:nSym - 1
    for k = 0:Ncbps - 1
        i = (Ncbps / 16) * mod(k, 16) + floor(k / 16);
        j = s * floor(i / s) + ...
            mod(i + Ncbps - floor(16 * i / Ncbps), s);
        out(sym * Ncbps + k + 1) = in(sym * Ncbps + j + 1);
    end
end
end

function pat = reference_puncture_pattern(codeRate)
switch codeRate
    case '1/2'
        pat = ones(2, 1);
    case '2/3'
        pat = [1; 1; 1; 0];
    case '3/4'
        pat = [1; 1; 1; 0; 0; 1];
    otherwise
        error('bad reference code rate');
end
end

function [out, mask] = reference_depuncture(in, codeRate)
in = in(:);
pat = reference_puncture_pattern(codeRate);
nPeriods = numel(in) / sum(pat);
if nPeriods ~= floor(nPeriods)
    error('input length is not compatible with puncture pattern');
end
mask = logical(repmat(pat, nPeriods, 1));
out = zeros(numel(mask), 1);
out(mask) = in;
end

function mask = reference_puncture_mask(n, codeRate)
pat = reference_puncture_pattern(codeRate);
nPeriods = n / numel(pat);
if nPeriods ~= floor(nPeriods)
    error('coded length is not compatible with puncture pattern');
end
mask = logical(repmat(pat, nPeriods, 1));
end

function bits = reference_decode_data(X, g, v, mbps, L)
r = rate_params(mbps);
if ~strcmp(r.codeRate, '1/2')
    error('reference decoder expects a rate-1/2 test case');
end
llr = reference_data_llr(X, g, v, r);
deint = reference_deinterleave(llr, r.Nbpsc, r.Ncbps);
depunct = reference_depuncture(deint, r.codeRate);
nInfo = 16 + 8 * L + 6;
trellis = poly2trellis(7, [133 171]);
decodedScrambled = vitdec(depunct(1:2 * nInfo), trellis, nInfo, ...
    'term', 'unquant');
decodedScrambled = decodedScrambled(:);
[descrambled, ~, ~] = descramble_data(decodedScrambled);
bits = descrambled(17:16 + 8 * L);
end

function llrVec = reference_data_llr(X, g, v, r)
[C, labels] = reference_constellation(r);
nSym = size(X, 2);
llr = zeros(r.Ncbps, nSym);
z = X ./ g;
nvar = v ./ (g.^2);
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
llrVec = llr(:);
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

function X48 = make_signal_symbols(bits)
r = rate_params(6);
coded = conv_encode(bits(:));
inter = interleave_bits(coded, r);
syms = map_symbols(inter, r);
X48 = reshape(syms, 48, 1);
end

function X = make_data_symbols(psduBits, mbps, seed)
r = rate_params(mbps);
psduBits = psduBits(:);
L = numel(psduBits) / 8;
Nsym = ceil((16 + 8 * L + 6) / r.Ndbps);
Npad = Nsym * r.Ndbps - (16 + 8 * L + 6);
dataBits = [zeros(16, 1); psduBits; zeros(6, 1); zeros(Npad, 1)];
scrambled = scramble_bits(dataBits, seed);
tailStart = 16 + 8 * L;
scrambled(tailStart + (1:6)) = 0;
coded = conv_encode(scrambled);
punct = puncture_bits(coded, r);
inter = interleave_bits(punct, r);
syms = map_symbols(inter, r);
X = reshape(syms, 48, Nsym);
end
