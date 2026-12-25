function tests = test_fixed_arithmetic
%TEST_FIXED_ARITHMETIC Unit tests of the fixed-point blocks (docs/FIXED_POINT.md).
%   Expected values are computed by hand, with double-precision formulas, or by
%   the fi reference in fixed/ref (bit-exact requirement).
tests = functiontests(localfunctions);
end

function setupOnce(testCase)
% setup.m leaves fixed/ref off the path on purpose.
refDir = fullfile(fileparts(fileparts(fileparts(mfilename('fullpath')))), 'fixed', 'ref');
testCase.TestData.refDir = refDir;
testCase.TestData.added = ~any(strcmpi(strsplit(path, pathsep), refDir));
addpath(refDir);
end

function teardownOnce(testCase)
if testCase.TestData.added
    rmpath(testCase.TestData.refDir);
end
end

% ---------- quantizer, rounding, saturation ----------

function test_quantizer_hand_values(testCase)
% 4 bits: LSB = 1/8 of full scale, range -8..7, ties towards +infinity.
fx = wide();
fx.inputBits = 4;
fx.inputGain = 1;
x = [0.1; -0.1; 0.0625; -0.0625; 0.9375; 1; -1; 1.2; -1.2; 2-2i; 0.5i];
expected = [1; -1; 1; 0; 7; 7; -8; 7; -8; 7-8i; 4i];
[xq, nSat] = fx_quantize_input(x, fx);
verifyEqual(testCase, xq, complex(expected));
% Clipped parts: 0.9375 (rounds to 8), 1, 1.2, -1.2, and both parts of 2-2i.
% -1 is exactly -8 and is not clipped.
verifyEqual(testCase, nSat, 6);

fx.inputGain = 2;
[xq, nSat] = fx_quantize_input([0.25; 0.5], fx);
verifyEqual(testCase, xq, complex([4; 7]));
verifyEqual(testCase, nSat, 1);
end

function test_quantizer_default_scaling(testCase)
% 12 bits and the nominal gain: RMS sqrt(52)/64 goes to -12 dBFS, so that
% amplitude becomes 2048*10^(-12/20) = 514.45.
fx = wide();
verifyEqual(testCase, fx.inputGain, 10^(-12/20)/(sqrt(52)/64), 'RelTol', 1e-12);
xq = fx_quantize_input(sqrt(52)/64 * [1; -1i], fx);
verifyEqual(testCase, xq, complex([514; -514i]));
end

function test_saturate_and_nearest_hand_values(testCase)
[v, nSat] = fx_saturate([-9; -8; 7; 8; 1+100i], 4);
verifyEqual(testCase, v, complex([-8; -8; 7; 7; 1+7i]));
verifyEqual(testCase, nSat, 3);
q = fx_nearest([2.5; -2.5; 2.4; -2.6; 1.5-1.5i]);
verifyEqual(testCase, q, complex([3; -2; 2; -3; 2-1i]));
end

% ---------- correlator and energies ----------

function test_correlator_hand_values(testCase)
[P, E1, E2, nSatP, nSatE] = fx_lag_corr([1; 1i; -1; 2], 2, 1, 12);
verifyEqual(testCase, complex(P), [2i; -2+1i]);
verifyEqual(testCase, E1, [2; 2]);
verifyEqual(testCase, E2, [2; 5]);
verifyEqual(testCase, [nSatP nSatE], [0 0]);
end

function test_correlator_against_double_formula(testCase)
% Integer inputs: the sums are exact. Against the unquantized signal the error
% of each sample is at most d = sqrt(2)/2 LSB, so
% |dP| <= sum (|a|+|b|)*d + L*d^2.
fx = wide();
fx.inputGain = 1;
s = stream(1);
x = 0.2*complex(randn(s, 400, 1), randn(s, 400, 1));
x = complex(min(max(real(x), -0.99), 0.99), min(max(imag(x), -0.99), 0.99));
xq = fx_quantize_input(x, fx);
scale = 2^(fx.inputBits - 1);
d = sqrt(2)/2/scale;
for cfgLN = [64 16; 64 64; 16 64]'
    L = cfgLN(1);
    N = cfgLN(2);
    [P, E1, E2] = fx_lag_corr(xq, L, N, fx.inputBits);
    [Pi, E1i, E2i] = direct_corr(xq, L, N);
    verifyEqual(testCase, P, Pi);
    verifyEqual(testCase, E1, E1i);
    verifyEqual(testCase, E2, E2i);
    Pf = direct_corr(x, L, N);
    bound = conv(abs(x(1+N:end)) + abs(x(1:end-N)), ones(L,1), 'valid')*d + L*d^2;
    verifyTrue(testCase, all(abs(P/scale^2 - Pf) <= bound));
end
end

function test_correlator_full_scale_does_not_overflow(testCase)
% All samples -FS-jFS: each product is 2*2048^2 = 2^23, 64 of them 2^29.
x = complex(-2048*ones(200, 1), -2048*ones(200, 1));
[P, E1, E2, nSatP, nSatE] = fx_lag_corr(x, 64, 16, 12);
n = 200 - 64 - 16 + 1;
verifyEqual(testCase, complex(P), complex(2^29*ones(n, 1)));
verifyEqual(testCase, E1, 2^29*ones(n, 1));
verifyEqual(testCase, E2, 2^29*ones(n, 1));
verifyEqual(testCase, [nSatP nSatE], [0 0]);
end

function test_block_norm_hand_values(testCase)
% 18-bit signed words hold at most 2^17-1, so 2^20 needs a shift of 4; floor.
[P, E1, E2] = fx_block_norm(4096-4096i, 2^20, 100, 18);
verifyEqual(testCase, [P E1 E2], [256-256i, 65536, 6]);
[P, E1, E2] = fx_block_norm(-100-7i, 100, 2^20, 18);
verifyEqual(testCase, [P E1 E2], [-7-1i, 6, 65536]);
[P, E1, E2] = fx_block_norm(5-3i, 2^17-1, 9, 18);
verifyEqual(testCase, [P E1 E2], [5-3i, 2^17-1, 9]);
end

function test_detect_hand_values(testCase)
% threshold 0.3 in u10.10 is 307/1024; with E1=E2=1000 the limit is |P| = 547.5.
fx = wide();
verifyTrue(testCase, fx_detect(548, 1000, 1000, 0.3, fx));
verifyFalse(testCase, fx_detect(547, 1000, 1000, 0.3, fx));
verifyTrue(testCase, fx_detect(547+40i, 1000, 1000, 0.3, fx));
verifyFalse(testCase, fx_detect(0, 0, 0, 0.3, fx));       % zero-energy guard
verifyFalse(testCase, fx_detect(0, 0, 1000, 0.3, fx));
end

function test_cp_sums_against_direct_sum(testCase)
p = ofdm_params();
fx = wide();
y = random_ints(2, 600, 2^14);
[P, E1, E2, nUsed, nSat] = fx_cp_sums(y, 11, 4, p, fx);
[Pe, E1e, E2e] = direct_cp(y, 11, 4);
verifyEqual(testCase, [P E1 E2 nUsed nSat_total(nSat)], [Pe E1e E2e 4 0]);
% 600 samples from start 301 hold only three complete symbols (80 each).
[P, E1, E2, nUsed] = fx_cp_sums(y, 301, 8, p, fx);
[Pe, E1e, E2e] = direct_cp(y, 301, 3);
verifyEqual(testCase, [P E1 E2 nUsed], [Pe E1e E2e 3]);
end

function test_ratio_hand_values(testCase)
% u17.16, floor, clipped to 1, 0 for a zero energy.
fx = wide();
verifyEqual(testCase, fx_ratio(1, 1, 3, fx), 21845);
verifyEqual(testCase, fx_ratio(100+100i, 200, 400, fx), 16384);
verifyEqual(testCase, fx_ratio(3+4i, 5, 5, fx), 65536);
verifyEqual(testCase, fx_ratio(10, 1, 1, fx), 65536);
verifyEqual(testCase, fx_ratio(7, 0, 3, fx), 0);
end

function test_ltf_reference_and_metric(testCase)
% Reference: the LTF symbol (samples 193..256 of a packet) in s8.9, nearest;
% no input gain. The largest part of the symbol is 0.16066, so the largest
% integer is round(512*0.16066) = 82.
p = ofdm_params();
fx = wide();
ref = fx_ltf_reference(p, fx);
pkt = tx_packet(zeros(80, 1), 6, [1 0 1 1 1 0 1]);
ltf = pkt(193:256);
verifySize(testCase, ref, [64 1]);
verifyLessThanOrEqual(testCase, max(abs(real(ref - 512*ltf))), 0.5 + 1e-9);
verifyLessThanOrEqual(testCase, max(abs(imag(ref - 512*ltf))), 0.5 + 1e-9);
verifyEqual(testCase, max(abs([real(ref); imag(ref)])), 82);

% rho against the double formula with the same integers. The block shift keeps
% the energy above 2^16 and floors c by less than 1 per part, and the divider
% floors to 2^-16: together below 1e-4.
s = stream(3);
for amplitude = [30 500 6000]
    y = amplitude * (8*ltf(mod((0:199)' - 60, 64) + 1) + ...
        0.2*complex(randn(s, 200, 1), randn(s, 200, 1)));
    y = complex(round(real(y)), round(imag(y)));
    dList = (1:137)';
    q = fx_ltf_rho(y, dList, p, fx);
    rho = zeros(numel(dList), 1);
    for k = 1:numel(dList)
        w = y(dList(k):dList(k) + 63);
        rho(k) = abs(ref' * w)^2 / (sum(abs(ref).^2) * sum(abs(w).^2));
    end
    verifyEqual(testCase, q(:)/2^16, min(rho, 1), 'AbsTol', 1e-4, ...
        sprintf('amplitude %d', amplitude));
end
end

% ---------- CORDIC ----------

function test_cordic_quadrants_and_axes(testCase)
% After N iterations the remaining angle is at most atan(2^-(N-1)). The 20-bit
% data path adds, in the worst case, one truncation of sqrt(2) LSB per iteration
% on a vector of at least 2^16, the input normalization one more, and the atan
% table half an angle LSB per iteration.
axesList = [1; 1i; -1; -1i; 1e12; 1e12i; -1e12; -1e12i; 1+1i; -1+1i; -1-1i; 1-1i; ...
    1e6+1i; -1e6+1i; -1e6-1i; 1e6-1i];
s = stream(4);
n = pick(400, 4000);
phi = 2*pi*(rand(s, n, 1) - 0.5);
r = 10.^(3 + 9*rand(s, n, 1));
v = [axesList; round(r.*cos(phi)) + 1i*round(r.*sin(phi))];
for N = [6 8 10 12 14 16 20]
    fx = wide();
    fx.cordicIter = N;
    bound = atan(2^-(N - 1)) + (N + 1)*sqrt(2)/2^16 + N*pi/2^24;
    err = cordic_errors(testCase, v, fx);
    verifyLessThanOrEqual(testCase, max(err), bound, sprintf('%d iterations', N));
end
end

function test_cordic_documented_accuracy(testCase)
% FIXED_POINT.md section 6: the largest error equals atan(2^-(N-1)) up to 14
% iterations, then stops at 5.7e-5 rad (20-bit data path). The two errors can
% add, so the limit is their sum (up to 14 iterations this is above the
% "equals" of the document by at most 5.7e-5 rad).
s = stream(5);
phi = 2*pi*(rand(s, pick(500, 2000), 1) - 0.5);
v = round(1e9*cos(phi)) + 1i*round(1e9*sin(phi));
for N = [6 8 10 12 14 16]
    fx = wide();
    fx.cordicIter = N;
    err = cordic_errors(testCase, v, fx);
    verifyLessThanOrEqual(testCase, max(err), atan(2^-(N - 1)) + 5.7e-5, ...
        sprintf('%d iterations', N));
end
end

function test_cordic_zero_vector(testCase)
[~, ok] = fx_cordic_angle(0, fixed_config());
verifyFalse(testCase, ok);
end

% ---------- NCO ----------

function test_nco_word_hand_values_and_resolution(testCase)
% word = angle/lag in units of 2^-24 turn, nearest, ties towards +infinity.
fx = wide();
verifyEqual(testCase, fx_nco_word(160, 16, fx), 10);
verifyEqual(testCase, fx_nco_word(168, 16, fx), 11);
verifyEqual(testCase, fx_nco_word(-168, 16, fx), -10);
verifyEqual(testCase, fx_nco_word(96, 64, fx), 2);
verifyEqual(testCase, fx_nco_word(-96, 64, fx), -1);
fx.ncoPhaseBits = 16;                      % 8 bits coarser than the angle
verifyEqual(testCase, fx_nco_word(3*16*256, 16, fx), 3);

% Frequency of the word against the true offset: CORDIC bound at 16 iterations
% as above (3.8e-4 rad over the lag) plus half a frequency step fs/2^N.
fs = 20e6;
s = stream(6);
for bits = [10 16 24]
    fx = wide();
    fx.ncoPhaseBits = bits;
    for lag = [16 64]
        for k = 1:pick(30, 300)
            f = (2*rand(s) - 1) * 0.45*fs/lag;
            v = 1e8*exp(2i*pi*f*lag/fs);
            a = fx_cordic_angle(complex(round(real(v)), round(imag(v))), fx);
            word = fx_nco_word(a, lag, fx);
            verifyEqual(testCase, word, round(word));
            verifyLessThanOrEqual(testCase, abs(word*fs/2^bits - f), ...
                3.8e-4*fs/(2*pi*lag) + fs/2^(bits + 1), ...
                sprintf('%d bits, lag %d, %.1f Hz', bits, lag, f));
        end
    end
end
end

function test_nco_table(testCase)
% s12.10: +1 = 1024, entries within half an LSB of cos and sin.
fx = wide();
[c, sn] = fx_nco_table(fx);
k = (0:4095)';
verifyEqual(testCase, numel(c), 4096);
verifyEqual(testCase, numel(sn), 4096);
verifyEqual(testCase, [c(1) sn(1) c(1025) sn(1025) c(2049) sn(3073)], ...
    [1024 0 0 1024 -1024 -1024]);
verifyLessThanOrEqual(testCase, max(abs(c(:) - 1024*cos(2*pi*k/4096))), 0.5 + 1e-9);
verifyLessThanOrEqual(testCase, max(abs(sn(:) - 1024*sin(2*pi*k/4096))), 0.5 + 1e-9);
end

function test_nco_phase_wrap_exact_cases(testCase)
% A quarter turn per sample wraps every 4 samples and uses exact table entries:
% the output is exactly 4*x*(-j)^n (2 guard bits). A negative word turns back.
fx = wide();
x = complex(1000*ones(1000, 1));
n = (0:999)';
seq = [1; -1i; -1; 1i];
[y, nSat] = fx_nco_rotate(x, 2^22, fx);
verifyEqual(testCase, complex(y), complex(4000*seq(mod(n, 4) + 1)));
verifyEqual(testCase, nSat, 0);
y = fx_nco_rotate(x, -2^22, fx);
verifyEqual(testCase, complex(y), complex(4000*conj(seq(mod(n, 4) + 1))));
end

function test_nco_smallest_step(testCase)
% One LSB of the word adds 2^-24 turn per sample: the first table address
% (2^-12 turn) is reached after 4096 samples, where the phasor is
% (1024 - 2j)/1024 and 4000*(-2/1024) = -7.8 rounds to -8.
fx = wide();
y = fx_nco_rotate(complex(1000*ones(4100, 1)), 1, fx);
verifyEqual(testCase, complex(y(1:4096)), complex(4000*ones(4096, 1)));
verifyEqual(testCase, y(4097), 4000 - 8i);
end

function test_nco_against_double_formula(testCase)
% Error bound per sample, as a fraction of |x|: phase truncation below 2*pi/2^12
% and table rounding sqrt(2)*2^-11; plus output rounding sqrt(2)/2 LSB (LSB =
% 2^-13 full scale). 40000 samples make the accumulator wrap many times.
fx = wide();
x = random_ints(7, 40000, 2048);
n = (0:numel(x) - 1)';
for word = [1 -1 524287 -524288 314159 -99991]
    [y, nSat] = fx_nco_rotate(x, word, fx);
    ideal = x/2048 .* exp(-2i*pi*mod(word*n, 2^24)/2^24);
    bound = abs(x)/2048*(2*pi/2^12 + sqrt(2)*2^-11) + sqrt(2)/2*2^-13;
    verifyTrue(testCase, all(abs(y/2^13 - ideal) <= bound), sprintf('word %d', word));
    verifyEqual(testCase, nSat, 0);
end
end

function test_nco_full_scale_cannot_saturate(testCase)
fx = wide();
x = complex(-2048*ones(1000, 1), -2048*ones(1000, 1));
[y, nSat] = fx_nco_rotate(x, 2^21, fx);   % 45 degrees per sample
verifyEqual(testCase, nSat, 0);
verifyLessThanOrEqual(testCase, max(abs([real(y); imag(y)])), 16383);
verifyEqual(testCase, max(abs([real(y); imag(y)])), 4*2048*sqrt(2), 'AbsTol', 6);
end

% ---------- fast code against the fi reference ----------

function test_bit_exact_quantizer(testCase)
for fx = variants()
    s = stream(8);
    fx.inputGain = 1;
    x = 0.8*complex(randn(s, 300, 1), randn(s, 300, 1));   % also saturates
    step = 2^(1 - fx.inputBits);
    x = [x; 1; -1; 1-1i; 0.5*step; -0.5*step; 1.5*step*1i; 1 - 0.5*step; 0]; %#ok<AGROW>
    [a, na] = fx_quantize_input(x, fx);
    [b, nb] = ref_quantize_input(x, fx);
    verifyEqual(testCase, complex(a), complex(b));
    verifyEqual(testCase, na, nb);
    verifyGreaterThan(testCase, na, 0);
end
end

function test_bit_exact_correlator_and_detection(testCase)
for fx = variants()
    sets = input_sets(fx.inputBits, 220);
    for k = 1:numel(sets)
        x = sets{k};
        id = sprintf('%d bits, set %d', fx.inputBits, k);
        [P, E1, E2] = fx_lag_corr(x, 64, 16, fx.inputBits);
        [Pr, E1r, E2r] = ref_lag_corr(x, 64, 16, fx.inputBits);
        verifyEqual(testCase, complex(P), complex(Pr), id);
        verifyEqual(testCase, E1, E1r, id);
        verifyEqual(testCase, E2, E2r, id);
        for d = 1:20:numel(P)
            [a, b, c] = fx_block_norm(P(d), E1(d), E2(d), fx.detBits);
            [ar, br, cr] = ref_block_norm(P(d), E1(d), E2(d), fx.detBits);
            verifyEqual(testCase, complex([a b c]), complex([ar br cr]), id);
            verifyEqual(testCase, logical(fx_detect(a, b, c, 0.3, fx)), ...
                logical(ref_detect(a, b, c, 0.3, fx)), id);
        end
    end
end
end

function test_bit_exact_cordic_and_word(testCase)
s = stream(9);
v = [1; 1i; -1; -1i; 0; 2^40; -2^40; -2^40*1i; 3-4i; -1e9-1i; ...
    round(1e9*randn(s, 20, 1)) + 1i*round(1e9*randn(s, 20, 1))];
for fx = variants()
    for k = 1:numel(v)
        [a, ok] = fx_cordic_angle(v(k), fx);
        [ar, okr] = ref_cordic_angle(complex(v(k)), fx);
        verifyEqual(testCase, logical(ok), logical(okr));
        if ok
            verifyEqual(testCase, a, ar, sprintf('v = %s', num2str(v(k))));
            for lag = [16 64]
                verifyEqual(testCase, fx_nco_word(a, lag, fx), ref_nco_word(a, lag, fx));
            end
        end
    end
end
end

function test_bit_exact_nco(testCase)
for fx = variants()
    sets = input_sets(fx.inputBits, 96);
    words = round([0.11 -0.23 0.031 -0.5 0.25]*2^(fx.ncoPhaseBits - 4));
    for k = 1:numel(sets)
        [a, na] = fx_nco_rotate(sets{k}, words(k), fx);
        [b, nb] = ref_nco_rotate(sets{k}, words(k), fx);
        verifyEqual(testCase, complex(a), complex(b), ...
            sprintf('%d bits, set %d', fx.inputBits, k));
        verifyEqual(testCase, na, nb);
    end
end
end

function test_bit_exact_ltf_and_cp_metrics(testCase)
% Corrected samples have B+1+g bits, so their sets are built with that width.
p = ofdm_params();
for fx = variants()
    sets = input_sets(fx.inputBits + 1 + fx.ncoGuardBits, 200);
    for k = 1:numel(sets)
        y = sets{k};
        id = sprintf('%d bits, set %d', fx.inputBits, k);
        dList = (1:pick(6, 60))';
        q = fx_ltf_rho(y, dList, p, fx);
        qr = ref_ltf_rho(y, dList, p, fx);
        verifyEqual(testCase, q(:), qr(:), id);
        [P, E1, E2] = fx_cp_sums(y, 3, 2, p, fx);
        [Pr, E1r, E2r, qr] = ref_cp_metric(y, 3, 2, p, fx);
        verifyEqual(testCase, complex([P E1 E2]), complex([Pr E1r E2r]), id);
        [a, b, c] = fx_block_norm(P, E1, E2, fx.detBits);
        verifyEqual(testCase, fx_ratio(a, b, c, fx), qr, id);
    end
end
end

% ---------- helpers ----------

function fx = wide()
% The 12/12/16 word lengths the limits and hand values assume (not the defaults).
fx = fixed_config();
fx.inputBits = 12;
fx.ncoAmpBits = 12;
fx.cordicIter = 16;
end

function list = variants()
% Default and two other word-length choices (1x3 struct, loop column by column).
a = fixed_config();
b = a;
b.inputBits = 6;
b.cordicIter = 8;
b.ncoPhaseBits = 16;
b.ncoAmpBits = 8;
c = a;
c.inputBits = 16;
c.cordicIter = 20;
c.ncoPhaseBits = 32;
c.ncoAmpBits = 14;
list = [a wide() b c];     % a is the default
end

function sets = input_sets(bits, n)
% Random, random full-scale signs, all -FS, all +FS, all zero.
top = 2^(bits - 1);
s = stream(100 + bits);
signs = (top - 1)*(rand(s, n, 2) > 0.5) - top*(rand(s, n, 2) > 0.5);
signs = min(max(signs, -top), top - 1);
sets = {random_ints(200 + bits, n, top), complex(signs(:,1), signs(:,2)), ...
    complex(-top*ones(n,1), -top*ones(n,1)), ...
    complex((top-1)*ones(n,1), (top-1)*ones(n,1)), complex(zeros(n,1), zeros(n,1))};
end

function x = random_ints(seed, n, top)
s = stream(seed);
x = complex(randi(s, [-top top-1], n, 1), randi(s, [-top top-1], n, 1));
end

function s = stream(seed)
s = RandStream('mt19937ar', 'Seed', seed);
end

function [P, E1, E2] = direct_corr(x, L, N)
n = numel(x) - L - N + 1;
P = complex(zeros(n, 1));
E1 = zeros(n, 1);
E2 = zeros(n, 1);
for d = 1:n
    a = x(d:d + L - 1);
    b = x(d + N:d + N + L - 1);
    P(d) = sum(b .* conj(a));
    E1(d) = sum(real(a).^2 + imag(a).^2);
    E2(d) = sum(real(b).^2 + imag(b).^2);
end
end

function [P, E1, E2] = direct_cp(y, d, nSym)
P = 0;
E1 = 0;
E2 = 0;
for m = 0:nSym - 1
    a = y(d + 80*m + (0:15));
    b = y(d + 80*m + 64 + (0:15));
    P = P + sum(b .* conj(a));
    E1 = E1 + sum(real(a).^2 + imag(a).^2);
    E2 = E2 + sum(real(b).^2 + imag(b).^2);
end
end

function n = nSat_total(nSat)
if isstruct(nSat)
    n = sum(cellfun(@(v) sum(v(:)), struct2cell(nSat)));
else
    n = sum(nSat(:));
end
end

function err = cordic_errors(testCase, v, fx)
% Angle error in rad against atan2, modulo one turn.
err = zeros(numel(v), 1);
for k = 1:numel(v)
    [a, ok] = fx_cordic_angle(v(k), fx);
    assertTrue(testCase, logical(ok));
    assertEqual(testCase, a, round(a));
    assertGreaterThanOrEqual(testCase, a, -2^23);
    assertLessThan(testCase, a, 2^23);
    d = 2*pi*a/2^24 - atan2(imag(v(k)), real(v(k)));
    err(k) = abs(mod(d + pi, 2*pi) - pi);
end
end

function v = pick(quickValue, fullValue)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    v = fullValue;
else
    v = quickValue;
end
end
