function tests = test_annexg
tests = functiontests(localfunctions);
end

function test_octets_to_bits(testCase)
a = annexg();
verifySize(testCase, a.octets, [100 1]);
verifySize(testCase, a.dataBits, [144 1]);
bits = octets_to_bits(a.octets);
verifySize(testCase, bits, [800 1]);
% Table G.13 bits 16..143 are the first 128 PSDU bits.
verifyEqual(testCase, bits(1:128), a.dataBits(17:144));
end

function test_signal_bits(testCase)
a = annexg();
verifySize(testCase, a.signalBits, [24 1]);
seed = [1 0 1 1 1 0 1];
[~, info] = tx_packet(octets_to_bits(a.octets), 36, seed);
verifySize(testCase, info.signalBits, [24 1]);
verifyEqual(testCase, info.signalBits, a.signalBits);
end

function test_scrambler_sequence(testCase)
a = annexg();
verifySize(testCase, a.scramblerSeq, [127 1]);
seed = [1 0 1 1 1 0 1];
seq = scramble_bits(zeros(127, 1), seed);
verifyEqual(testCase, seq, a.scramblerSeq);
end

function test_seed_1011101_tables(testCase)
a = annexg();
seed = [1 0 1 1 1 0 1];
[~, info] = tx_packet(octets_to_bits(a.octets), 36, seed);

% Table G.17 bits 720..863.
verifyEqual(testCase, info.scrambledBits(721:864), a.scrambledBits);

% Table G.22 is in subcarrier order -32..31; info.grid is in FFT bin order.
expectedGrid = zeros(64, 1);
for idx = 1:64
    k = idx - 33;
    expectedGrid(mod(k, 64) + 1) = a.dataGrid(idx);
end
verifySize(testCase, info.grid, [64 6]);
verifyEqual(testCase, info.grid(:, 1), expectedGrid, 'AbsTol', 0.001);
end

function test_packet_table_g24(testCase)
a = annexg();
verifySize(testCase, a.packet, [881 1]);
verifyTrue(testCase, ~isreal(a.packet));
verifyTrue(testCase, all(isfinite(a.packet)));

% The 1999 tables are inconsistent: G.5.2/G.15 use seed 1011101, while
% Table G.24 DATA matches an all-ones seed.
seed = [1 1 1 1 1 1 1];
[x, info] = tx_packet(octets_to_bits(a.octets), 36, seed);
verifyEqual(testCase, info.lengthOctets, 100);
verifyEqual(testCase, info.Nsym, 6);
verifySize(testCase, x, [880 1]);

skipped = [0 160 320 400 480 560 640 720 800 880];
tol = 0.0015;
bad = zeros(0, 1);
for i = 0:880
    if any(skipped == i)
        continue;
    end
    expected = a.packet(i + 1);
    actual = x(i + 1);
    if abs(real(actual) - real(expected)) > tol || ...
       abs(imag(actual) - imag(expected)) > tol
        bad(end + 1, 1) = i; %#ok<AGROW>
        fprintf(['Mismatch at 0-based sample %d (packet(%d)): ' ...
                 'table %.6f%+.6fi, tx_packet %.6f%+.6fi\n'], ...
                i, i + 1, real(expected), imag(expected), ...
                real(actual), imag(actual));
    end
end
verifyTrue(testCase, isempty(bad), ...
    sprintf('%d non-skipped Annex G samples mismatch.', numel(bad)));
end
