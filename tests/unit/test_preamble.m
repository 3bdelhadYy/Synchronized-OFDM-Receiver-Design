function tests = test_preamble
tests = functiontests(localfunctions);
end

function test_stf_sequence(testCase)
p = ofdm_params();
s = tx_stf(p);
stfFreq = reference_stf_freq();

verifySize(testCase, s, [160 1]);
x64 = ifft(stfFreq);
expected = repmat(x64(1:16), 10, 1);
verifyEqual(testCase, s, expected, 'AbsTol', 1e-12);

% Ten repetitions of the 16-sample short symbol.
verifyEqual(testCase, s(1:144), s(17:160), 'AbsTol', 1e-12);
for k = 0:9
    verifyEqual(testCase, s(16*k + (1:16)), s(1:16), 'AbsTol', 1e-12);
end
verifyEqual(testCase, p.stfFreq, stfFreq, 'AbsTol', 1e-12);
verifyEqual(testCase, fft(repmat(s(1:16), 4, 1)), stfFreq, 'AbsTol', 1e-10);
end

function test_ltf_sequence(testCase)
p = ofdm_params();
l = tx_ltf(p);
ltfFreq = reference_ltf_freq();

verifySize(testCase, l, [160 1]);
x64 = ifft(ltfFreq);
expected = [x64(33:64); x64; x64];
verifyEqual(testCase, l, expected, 'AbsTol', 1e-12);

% The guard is the end of the long symbol, and both long symbols are equal.
verifyEqual(testCase, l(1:32), l(65:96), 'AbsTol', 1e-12);
verifyEqual(testCase, l(1:32), l(129:160), 'AbsTol', 1e-12);
verifyEqual(testCase, l(33:96), l(97:160), 'AbsTol', 1e-12);
verifyEqual(testCase, p.ltfFreq, ltfFreq, 'AbsTol', 1e-12);
verifyEqual(testCase, fft(l(33:96)), ltfFreq, 'AbsTol', 1e-10);
verifyEqual(testCase, fft(l(97:160)), ltfFreq, 'AbsTol', 1e-10);
end

function test_preamble_lengths(testCase)
p = ofdm_params();
s = tx_stf(p);
l = tx_ltf(p);
verifyEqual(testCase, numel([s; l]), 320);
verifyEqual(testCase, p.stfLen + p.ltfLen, p.preambleLen);
verifyEqual(testCase, p.ltfGi + 2 * p.Nfft, p.ltfLen);
verifyEqual(testCase, 10 * (p.Nfft / 4), p.stfLen);
end

function f = reference_stf_freq()
f = zeros(64, 1);
nonzero = [ -24,  1+1j; -20, -1-1j; -16,  1+1j; -12, -1-1j; ...
             -8, -1-1j;  -4,  1+1j;   4, -1-1j;   8, -1-1j; ...
             12,  1+1j;  16,  1+1j;  20,  1+1j;  24,  1+1j];
scale = sqrt(13/6);
for k = 1:size(nonzero, 1)
    f(mod(nonzero(k, 1), 64) + 1) = nonzero(k, 2) * scale;
end
end

function f = reference_ltf_freq()
L = [1 1 -1 -1 1 1 -1 1 -1 1 1 1 1 1 1 -1 -1 1 1 -1 1 -1 1 1 1 1 0 ...
     1 -1 -1 1 1 -1 1 -1 1 -1 -1 -1 -1 -1 1 1 -1 -1 1 -1 1 -1 1 1 1 1];
assert(numel(L) == 53);
f = zeros(64, 1);
for idx = 1:53
    k = idx - 27;
    f(mod(k, 64) + 1) = L(idx);
end
end
