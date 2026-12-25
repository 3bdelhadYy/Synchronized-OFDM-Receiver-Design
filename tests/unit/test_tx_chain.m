function tests = test_tx_chain
tests = functiontests(localfunctions);
end

function test_scrambler_known_sequence_and_inverse(testCase)
seqString = ['00001110' '11110010' '11001001' '00000010' ...
             '00100110' '00101110' '10110110' '00001100' ...
             '11010100' '11100111' '10110100' '00101010' ...
             '11111010' '01010001' '10111000' '1111111'];
expected = double(seqString') - double('0');
verifyEqual(testCase, numel(expected), 127);
seedOnes = ones(1, 7);
mask = scramble_bits(zeros(127, 1), seedOnes);
verifyEqual(testCase, mask, expected);

seed = [1 0 1 1 1 0 1];
bits = mod((0:299)' * 7 + floor((0:299)' / 5), 2);
out = scramble_bits(bits, seed);
expectedOut = mod(bits + ref_scramble_mask(seed, numel(bits)), 2);
verifyEqual(testCase, out, expectedOut);
verifyEqual(testCase, scramble_bits(out, seed), bits);
verifySize(testCase, out, [300 1]);
end

function test_octet_bit_round_trip_and_lsb_order(testCase)
bytes = [1; 2; 128; 255; 74; 0; 165; 90];
bits = octets_to_bits(bytes);
verifySize(testCase, bits, [64 1]);
expected = zeros(64, 1);
for i = 1:numel(bytes)
    for b = 0:7
        expected((i-1)*8 + b + 1) = mod(floor(bytes(i) / 2^b), 2);
    end
end
verifyEqual(testCase, bits, expected);
verifyEqual(testCase, bits_to_octets(bits), bytes);

allBytes = (0:255)';
verifyEqual(testCase, bits_to_octets(octets_to_bits(allBytes)), allBytes);
b = mod((0:799)' * 13 + 7, 2);
verifyEqual(testCase, octets_to_bits(bits_to_octets(b)), b);
end

function test_convolutional_encoder_against_shift_register(testCase)
vectors = {zeros(11, 1), [1; zeros(15, 1)], [1; 1; 1; 1; 1; 1; 1; 1], ...
           mod((0:23)' * 5 + floor((0:23)' / 3), 2)};
for k = 1:numel(vectors)
    bits = vectors{k};
    actual = conv_encode(bits);
    verifySize(testCase, actual, [2 * numel(bits), 1]);
    verifyEqual(testCase, actual, ref_conv(bits));
end
end

function test_puncturing_order_all_rates(testCase)
coded = mod((1:48)' * 7 + floor((0:47)' / 3), 2);
rates = [6 9 12 18 24 36 48 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    actual = puncture_bits(coded, r);
    expected = ref_puncture(coded, r.codeRate);
    verifyEqual(testCase, actual, expected);
    verifySize(testCase, actual, [numel(expected) 1]);
end
end

function test_interleaver_equations_all_ncbps(testCase)
rates = [6 9 12 18 24 36 48 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    n = 2 * r.Ncbps;
    bits = mod((0:n-1)' * 11 + floor((0:n-1)' / 7), 2);
    actual = interleave_bits(bits, r);
    expected = ref_interleave(bits, r.Nbpsc, r.Ncbps);
    verifySize(testCase, actual, [n 1]);
    verifyEqual(testCase, actual, expected);
end
end

function test_constellation_points_and_average_power(testCase)
rates = [6 9 12 18 24 36 48 54];
for k = 1:numel(rates)
    r = rate_params(rates(k));
    groups = 2^r.Nbpsc;
    bits = zeros(groups * r.Nbpsc, 1);
    for g = 0:groups-1
        for j = 0:r.Nbpsc-1
            bits(g * r.Nbpsc + j + 1) = mod(floor(g / 2^j), 2);
        end
    end
    actual = map_symbols(bits, r);
    expected = ref_map(bits, r.modulation, r.Kmod);
    verifySize(testCase, actual, [groups 1]);
    verifyEqual(testCase, actual, expected, 'AbsTol', 1e-12);
    verifyEqual(testCase, mean(abs(actual).^2), 1, 'AbsTol', 1e-12);
end

checkBits = [0; 1; 1; 1];
r16 = rate_params(24);
verifyEqual(testCase, map_symbols(checkBits, r16), (-1 + 1j) / sqrt(10), 'AbsTol', 1e-12);
end

function test_ofdm_modulation_grid_and_pilots(testCase)
p = ofdm_params();
dataSyms = complex(repmat((1:48)' / 100, 1, 3), repmat((48:-1:1)' / 200, 1, 3));
[x, grid] = ofdm_modulate(dataSyms, 126, p);
[expectedX, expectedGrid] = ref_ofdm_modulate(dataSyms, 126);
verifySize(testCase, x, [240 1]);
verifySize(testCase, grid, [64 3]);
verifyEqual(testCase, grid, expectedGrid, 'AbsTol', 1e-12);
verifyEqual(testCase, x, expectedX, 'AbsTol', 1e-10);
end

function test_signal_field_bits_and_waveform(testCase)
p = ofdm_params();
rates = [6 9 12 18 24 36 48 54];
lengths = [1 100 4095];
for a = 1:numel(rates)
    for b = 1:numel(lengths)
        [x, bits, syms] = tx_signal_field(rates(a), lengths(b), p);
        expectedBits = ref_signal_bits(rates(a), lengths(b));
        [expectedX, expectedSyms] = ref_signal_field(rates(a), lengths(b));
        verifySize(testCase, x, [80 1]);
        verifySize(testCase, bits, [24 1]);
        verifySize(testCase, syms, [48 1]);
        verifyEqual(testCase, bits, expectedBits);
        verifyEqual(testCase, syms, expectedSyms, 'AbsTol', 1e-12);
        verifyEqual(testCase, x, expectedX, 'AbsTol', 1e-10);
    end
end
end

function test_packet_chain_all_rates(testCase)
rates = [6 9 12 18 24 36 48 54];
octets = mod((0:16)' * 13 + 5, 256);
psduBits = ref_octets_to_bits(octets);
seed = [1 0 1 1 1 0 1];

for k = 1:numel(rates)
    mbps = rates(k);
    [x, info] = tx_packet(psduBits, mbps, seed);
    e = ref_packet_parts(psduBits, mbps, seed);
    verifyEqual(testCase, x, [e.preamble; e.xSignal; e.xData], 'AbsTol', 1e-10);
    verifyEqual(testCase, info.rate, mbps);
    verifyEqual(testCase, info.seed(:)', seed);
    verifyEqual(testCase, info.lengthOctets, numel(psduBits) / 8);
    verifyEqual(testCase, info.Nsym, e.Nsym);
    verifyEqual(testCase, info.psduBits, psduBits);
    verifyEqual(testCase, info.signalBits, e.signalBits);
    verifyEqual(testCase, info.dataBits, e.dataBits);
    verifyEqual(testCase, info.scrambledBits, e.scrambledBits);
    verifyEqual(testCase, info.codedBits, e.codedBits);
    verifyEqual(testCase, info.interleavedBits, e.interleavedBits);
    verifyEqual(testCase, info.dataSyms, e.dataSyms, 'AbsTol', 1e-12);
    verifyEqual(testCase, info.grid, e.grid, 'AbsTol', 1e-12);
    verifyEqual(testCase, numel(x), 320 + 80 * (1 + e.Nsym));
    verifyEqual(testCase, info.stfStart, 1);
    verifyEqual(testCase, info.ltfStart, 161);
    verifyEqual(testCase, info.ltf1Start, 193);
    verifyEqual(testCase, info.ltf2Start, 257);
    verifyEqual(testCase, info.signalStart, 321);
    verifyEqual(testCase, info.dataStart, 401);
end
end

function test_packet_padding_tail_and_default_seed(testCase)
psduBits = ref_octets_to_bits([170; 85; 1; 128; 0; 255; 19]);
seed = [1 0 1 1 1 0 1];
[x, info] = tx_packet(psduBits, 6, seed);
expected = ref_packet_parts(psduBits, 6, seed);
verifyEqual(testCase, info.dataBits, expected.dataBits);
verifyEqual(testCase, info.scrambledBits, expected.scrambledBits);
verifyEqual(testCase, info.codedBits, expected.codedBits);
verifyEqual(testCase, info.interleavedBits, expected.interleavedBits);
verifyEqual(testCase, info.dataSyms, expected.dataSyms, 'AbsTol', 1e-12);
verifyEqual(testCase, info.grid, expected.grid, 'AbsTol', 1e-12);
verifyEqual(testCase, x, [expected.preamble; expected.xSignal; expected.xData], 'AbsTol', 1e-10);

L = numel(psduBits) / 8;
tail = 16 + 8 * L;
verifyEqual(testCase, info.Nsym, 4);
verifyEqual(testCase, info.dataBits(1:16), zeros(16, 1));
verifyEqual(testCase, info.dataBits(17:16+8*L), psduBits);
verifyEqual(testCase, info.dataBits(tail+1:tail+6), zeros(6, 1));
verifyEqual(testCase, info.scrambledBits(tail+1:tail+6), zeros(6, 1));
verifyTrue(testCase, any(info.scrambledBits(tail+7:end) ~= 0));

[xDefault, infoDefault] = tx_packet(psduBits, 36);
[xExplicit, infoExplicit] = tx_packet(psduBits, 36, seed);
verifyEqual(testCase, xDefault, xExplicit, 'AbsTol', 1e-12);
verifyEqual(testCase, infoDefault.seed(:)', seed);
verifyEqual(testCase, infoExplicit.seed(:)', seed);
end

% ---------- independent reference models used by the tests ----------

function bits = ref_octets_to_bits(octets)
bits = zeros(8 * numel(octets), 1);
for i = 1:numel(octets)
    for b = 0:7
        bits((i-1)*8 + b + 1) = mod(floor(octets(i) / 2^b), 2);
    end
end
end

function mask = ref_scramble_mask(seed, n)
state = seed(:)';
mask = zeros(n, 1);
for k = 1:n
    fb = mod(state(7) + state(4), 2);
    mask(k) = fb;
    state = [fb, state(1:6)];
end
end

function out = ref_scramble(bits, seed)
out = mod(bits(:) + ref_scramble_mask(seed, numel(bits)), 2);
end

function out = ref_conv(bits)
x = bits(:);
n = numel(x);
out = zeros(2 * n, 1);
g0 = [1 0 1 1 0 1 1];
g1 = [1 1 1 1 0 0 1];
for k = 1:n
    a = 0;
    b = 0;
    for j = 1:7
        if k - j + 1 >= 1
            bit = x(k - j + 1);
        else
            bit = 0;
        end
        a = mod(a + g0(j) * bit, 2);
        b = mod(b + g1(j) * bit, 2);
    end
    out(2*k - 1) = a;
    out(2*k) = b;
end
end

function out = ref_puncture(coded, codeRate)
switch codeRate
    case '1/2'
        pat = 1;
    case '2/3'
        pat = [1; 1; 1; 0];
    case '3/4'
        pat = [1; 1; 1; 0; 0; 1];
    otherwise
        error('bad reference rate');
end
mask = repmat(pat, ceil(numel(coded) / numel(pat)), 1);
mask = mask(1:numel(coded));
out = coded(logical(mask));
out = out(:);
end

function out = ref_interleave(bits, Nbpsc, Ncbps)
bits = bits(:);
nSym = numel(bits) / Ncbps;
s = max(Nbpsc / 2, 1);
out = zeros(numel(bits), 1);
for sym = 0:nSym-1
    for k = 0:Ncbps-1
        i = (Ncbps / 16) * mod(k, 16) + floor(k / 16);
        j = s * floor(i / s) + mod(i + Ncbps - floor(16 * i / Ncbps), s);
        out(sym * Ncbps + j + 1) = bits(sym * Ncbps + k + 1);
    end
end
end

function syms = ref_map(bits, modulation, Kmod)
bits = bits(:);
switch modulation
    case 'BPSK'
        nbpsc = 1;
    case 'QPSK'
        nbpsc = 2;
    case '16QAM'
        nbpsc = 4;
    case '64QAM'
        nbpsc = 6;
    otherwise
        error('bad reference modulation');
end
nGroups = numel(bits) / nbpsc;
syms = zeros(nGroups, 1);
v4 = [-3 -1 3 1];
v6 = [-7 -5 -1 -3 7 5 1 3];
for g = 0:nGroups-1
    b = bits(g * nbpsc + (1:nbpsc));
    switch modulation
        case 'BPSK'
            I = 2 * b(1) - 1;
            Q = 0;
        case 'QPSK'
            I = 2 * b(1) - 1;
            Q = 2 * b(2) - 1;
        case '16QAM'
            I = v4(2 * b(1) + b(2) + 1);
            Q = v4(2 * b(3) + b(4) + 1);
        case '64QAM'
            I = v6(4 * b(1) + 2 * b(2) + b(3) + 1);
            Q = v6(4 * b(4) + 2 * b(5) + b(6) + 1);
    end
    syms(g + 1) = (I + 1j * Q) * Kmod;
end
end

function r = ref_rate(mbps)
switch mbps
    case 6
        r = struct('modulation', 'BPSK', 'Nbpsc', 1, 'Ncbps', 48, 'Ndbps', 24, 'codeRate', '1/2');
    case 9
        r = struct('modulation', 'BPSK', 'Nbpsc', 1, 'Ncbps', 48, 'Ndbps', 36, 'codeRate', '3/4');
    case 12
        r = struct('modulation', 'QPSK', 'Nbpsc', 2, 'Ncbps', 96, 'Ndbps', 48, 'codeRate', '1/2');
    case 18
        r = struct('modulation', 'QPSK', 'Nbpsc', 2, 'Ncbps', 96, 'Ndbps', 72, 'codeRate', '3/4');
    case 24
        r = struct('modulation', '16QAM', 'Nbpsc', 4, 'Ncbps', 192, 'Ndbps', 96, 'codeRate', '1/2');
    case 36
        r = struct('modulation', '16QAM', 'Nbpsc', 4, 'Ncbps', 192, 'Ndbps', 144, 'codeRate', '3/4');
    case 48
        r = struct('modulation', '64QAM', 'Nbpsc', 6, 'Ncbps', 288, 'Ndbps', 192, 'codeRate', '2/3');
    case 54
        r = struct('modulation', '64QAM', 'Nbpsc', 6, 'Ncbps', 288, 'Ndbps', 216, 'codeRate', '3/4');
    otherwise
        error('bad reference rate');
end
end

function bits = ref_signal_bits(mbps, L)
switch mbps
    case 6
        rateBits = [1; 1; 0; 1];
    case 9
        rateBits = [1; 1; 1; 1];
    case 12
        rateBits = [0; 1; 0; 1];
    case 18
        rateBits = [0; 1; 1; 1];
    case 24
        rateBits = [1; 0; 0; 1];
    case 36
        rateBits = [1; 0; 1; 1];
    case 48
        rateBits = [0; 0; 0; 1];
    case 54
        rateBits = [0; 0; 1; 1];
    otherwise
        error('bad reference rate');
end
lenBits = zeros(12, 1);
for b = 0:11
    lenBits(b + 1) = mod(floor(L / 2^b), 2);
end
head = [rateBits; 0; lenBits];
parity = mod(sum(head), 2);
bits = [head; parity; zeros(6, 1)];
end

function [x, syms] = ref_signal_field(mbps, L)
bits = ref_signal_bits(mbps, L);
r6 = ref_rate(6);
coded = ref_conv(bits);
inter = ref_interleave(coded, r6.Nbpsc, r6.Ncbps);
syms = ref_map(inter, r6.modulation, 1);
x = ref_ofdm_modulate(syms, 0);
end

function [x, grid] = ref_ofdm_modulate(dataSyms, firstPilotIdx)
% firstPilotIdx is 0-based: symbol n uses p_(firstPilotIdx+n).
dataSc = (-26:26)';
pilotSc = [-21; -7; 7; 21];
dataSc = dataSc(dataSc ~= 0 & ~ismember(dataSc, pilotSc));
pilotVals = [1; 1; 1; -1];
mask = ref_scramble_mask(ones(1, 7), 127);
pilotPol = 1 - 2 * mask;
nSym = size(dataSyms, 2);
x = zeros(80 * nSym, 1);
grid = zeros(64, nSym);
for n = 0:nSym-1
    g = zeros(64, 1);
    g(mod(dataSc, 64) + 1) = dataSyms(:, n + 1);
    pol = pilotPol(mod(firstPilotIdx + n, 127) + 1);
    g(mod(pilotSc, 64) + 1) = pilotVals * pol;
    z = ifft(g);
    grid(:, n + 1) = g;
    x(n * 80 + (1:80)) = [z(49:64); z];
end
end

function p = ref_preamble()
% Preamble from the standard sequences in Equations (6) and (8).
stfFreq = zeros(64, 1);
nz = [-24, 1+1j; -20, -1-1j; -16, 1+1j; -12, -1-1j; ...
      -8, -1-1j; -4, 1+1j; 4, -1-1j; 8, -1-1j; ...
      12, 1+1j; 16, 1+1j; 20, 1+1j; 24, 1+1j];
for k = 1:size(nz, 1)
    stfFreq(mod(nz(k, 1), 64) + 1) = nz(k, 2) * sqrt(13/6);
end
stf64 = ifft(stfFreq);
stf = repmat(stf64(1:16), 10, 1);

L = [1 1 -1 -1 1 1 -1 1 -1 1 1 1 1 1 1 -1 -1 1 1 -1 1 -1 1 1 1 1 0 ...
     1 -1 -1 1 1 -1 1 -1 1 -1 -1 -1 -1 -1 1 1 -1 -1 1 -1 1 -1 1 1 1 1];
ltfFreq = zeros(64, 1);
for idx = 1:53
    ltfFreq(mod(idx - 27, 64) + 1) = L(idx);
end
ltf64 = ifft(ltfFreq);
ltf = [ltf64(33:64); ltf64; ltf64];
p = [stf; ltf];
end

function e = ref_packet_parts(psduBits, mbps, seed)
e = struct();
r = ref_rate(mbps);
L = numel(psduBits) / 8;
e.Nsym = ceil((16 + 8 * L + 6) / r.Ndbps);
Npad = e.Nsym * r.Ndbps - (16 + 8 * L + 6);
e.dataBits = [zeros(16, 1); psduBits(:); zeros(6, 1); zeros(Npad, 1)];
e.scrambledBits = ref_scramble(e.dataBits, seed);
tailStart = 16 + 8 * L;
e.scrambledBits(tailStart + (1:6)) = 0;
coded = ref_conv(e.scrambledBits);
e.codedBits = ref_puncture(coded, r.codeRate);
e.interleavedBits = ref_interleave(e.codedBits, r.Nbpsc, r.Ncbps);
Kmod = ref_kmod(r.modulation);
e.dataSyms = reshape(ref_map(e.interleavedBits, r.modulation, Kmod), 48, e.Nsym);
[e.xData, e.grid] = ref_ofdm_modulate(e.dataSyms, 1);
e.signalBits = ref_signal_bits(mbps, L);
[e.xSignal, ~] = ref_signal_field(mbps, L);
e.preamble = ref_preamble();
end

function v = ref_kmod(modulation)
switch modulation
    case 'BPSK'
        v = 1;
    case 'QPSK'
        v = 1 / sqrt(2);
    case '16QAM'
        v = 1 / sqrt(10);
    case '64QAM'
        v = 1 / sqrt(42);
    otherwise
        error('bad reference modulation');
end
end
