function tests = test_config
tests = functiontests(localfunctions);
end

function test_ofdm_parameters(testCase)
p = ofdm_params();
expectedSc = (-26:26)';
pilotSc = [-21; -7; 7; 21];
dataSc = expectedSc(expectedSc ~= 0 & ~ismember(expectedSc, pilotSc));
activeSc = expectedSc(expectedSc ~= 0);

verifyEqual(testCase, p.fs, 20e6);
verifyEqual(testCase, p.Nfft, 64);
verifyEqual(testCase, p.Ncp, 16);
verifyEqual(testCase, p.Nsym, 80);
verifyEqual(testCase, p.stfLen, 160);
verifyEqual(testCase, p.ltfLen, 160);
verifyEqual(testCase, p.ltfGi, 32);
verifyEqual(testCase, p.preambleLen, 320);

verifySize(testCase, p.dataSc, [48 1]);
verifySize(testCase, p.pilotSc, [4 1]);
verifySize(testCase, p.pilotVals, [4 1]);
verifySize(testCase, p.activeSc, [52 1]);
verifyEqual(testCase, p.dataSc, dataSc);
verifyEqual(testCase, p.pilotSc, pilotSc);
verifyEqual(testCase, p.pilotVals, [1; 1; 1; -1]);
verifyEqual(testCase, p.activeSc, activeSc);

verifyEqual(testCase, p.dataBins, mod(dataSc, 64) + 1);
verifyEqual(testCase, p.pilotBins, mod(pilotSc, 64) + 1);
verifyEqual(testCase, p.activeBins, mod(activeSc, 64) + 1);
verifySize(testCase, p.dataBins, [48 1]);
verifySize(testCase, p.pilotBins, [4 1]);
verifySize(testCase, p.activeBins, [52 1]);
verifySize(testCase, p.stfFreq, [64 1]);
verifySize(testCase, p.ltfFreq, [64 1]);
end

function test_pilot_polarity_sequence(testCase)
p = ofdm_params();
state = ones(1, 7);
expected = zeros(127, 1);
for k = 1:127
    fb = mod(state(7) + state(4), 2);
    expected(k) = 1 - 2 * fb;
    state = [fb, state(1:6)];
end
verifySize(testCase, p.pilotPolarity, [127 1]);
verifyEqual(testCase, p.pilotPolarity, expected);
verifyEqual(testCase, p.pilotPolarity(1:8)', [1 1 1 1 -1 -1 -1 1]);
verifyTrue(testCase, all(abs(p.pilotPolarity) == 1));
end

function test_rate_table_and_puncturing(testCase)
mbps = [6; 9; 12; 18; 24; 36; 48; 54];
mods = {'BPSK'; 'BPSK'; 'QPSK'; 'QPSK'; '16QAM'; '16QAM'; '64QAM'; '64QAM'};
nbpsc = [1; 1; 2; 2; 4; 4; 6; 6];
ncbps = [48; 48; 96; 96; 192; 192; 288; 288];
ndbps = [24; 36; 48; 72; 96; 144; 192; 216];
rates = {'1/2'; '3/4'; '1/2'; '3/4'; '1/2'; '3/4'; '2/3'; '3/4'};
rateBits = {[1;1;0;1], [1;1;1;1], [0;1;0;1], [0;1;1;1], ...
            [1;0;0;1], [1;0;1;1], [0;0;0;1], [0;0;1;1]};
patterns = {ones(2,1), [1;1;1;0;0;1], ones(2,1), [1;1;1;0;0;1], ...
            ones(2,1), [1;1;1;0;0;1], [1;1;1;0], [1;1;1;0;0;1]};
kmods = [1; 1; 1/sqrt(2); 1/sqrt(2); 1/sqrt(10); 1/sqrt(10); 1/sqrt(42); 1/sqrt(42)];

for k = 1:numel(mbps)
    r = rate_params(mbps(k));
    verifyEqual(testCase, r.mbps, mbps(k));
    verifyEqual(testCase, r.modulation, mods{k});
    verifyEqual(testCase, r.Nbpsc, nbpsc(k));
    verifyEqual(testCase, r.Ncbps, ncbps(k));
    verifyEqual(testCase, r.Ndbps, ndbps(k));
    verifyEqual(testCase, r.codeRate, rates{k});
    verifyEqual(testCase, r.rateBits, rateBits{k});
    verifyEqual(testCase, r.Kmod, kmods(k), 'AbsTol', 1e-12);

    verifySize(testCase, r.puncVec, [numel(r.puncVec) 1]);
    verifyTrue(testCase, all(r.puncVec == 0 | r.puncVec == 1));
    pat = patterns{k};
    verifyTrue(testCase, numel(r.puncVec) >= numel(pat));
    verifyEqual(testCase, mod(numel(r.puncVec), numel(pat)), 0);
    verifyEqual(testCase, r.puncVec, repmat(pat, numel(r.puncVec) / numel(pat), 1));

    keptFraction = mean(r.puncVec);
    effectiveRate = 0.5 / keptFraction;
    verifyEqual(testCase, effectiveRate, r.Ndbps / r.Ncbps, 'AbsTol', 1e-12);
    verifyTrue(testCase, isfield(r, 'codeRateNum'));
    if isnumeric(r.codeRateNum) && isscalar(r.codeRateNum)
        verifyEqual(testCase, r.codeRateNum, r.Ndbps / r.Ncbps, 'AbsTol', 1e-12);
    end
end
end

function test_invalid_rate_rejected(testCase)
didThrow = false;
try
    rate_params(7);
catch
    didThrow = true;
end
verifyTrue(testCase, didThrow);
end
