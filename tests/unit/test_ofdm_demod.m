function tests = test_ofdm_demod
tests = functiontests(localfunctions);
end

function test_recovers_grid_at_zero_backoff(testCase)
p = ofdm_params();
psduBits = octets_to_bits(mod((0:49)' * 37 + 11, 256));
seed = [1 0 1 1 1 0 1];
[x, info] = tx_packet(psduBits, 24, seed);

[Y, ok] = ofdm_demod(x, info.dataStart, info.Nsym, 0, p);
verifyTrue(testCase, ok);
verifySize(testCase, Y, [64, info.Nsym]);
verifyEqual(testCase, Y, info.grid, 'AbsTol', 1e-11);
end

function test_backoff_produces_expected_phase_slope(testCase)
p = ofdm_params();
psduBits = octets_to_bits(mod((0:49)' * 37 + 11, 256));
seed = [1 0 1 1 1 0 1];
[x, info] = tx_packet(psduBits, 24, seed);

binIndex = (0:63)';
for backoff = [1 4 16]
    [Y, ok] = ofdm_demod(x, info.dataStart, info.Nsym, backoff, p);
    verifyTrue(testCase, ok);
    verifySize(testCase, Y, [64, info.Nsym]);

    expected = info.grid .* exp(-1j * 2 * pi * binIndex * backoff / 64);
    verifyEqual(testCase, Y, expected, 'AbsTol', 1e-11);

    % Same slope expressed with the signed subcarrier numbers.
    expectedActive = info.grid(p.activeBins, :) .* ...
        exp(-1j * 2 * pi * p.activeSc * backoff / 64);
    verifyEqual(testCase, Y(p.activeBins, :), expectedActive, 'AbsTol', 1e-11);
end
end

function test_short_input_returns_ok_false(testCase)
p = ofdm_params();

[~, ok] = ofdm_demod(zeros(40, 1), 1, 1, 0, p);
verifyFalse(testCase, ok);

psduBits = octets_to_bits(mod((0:19)' * 31 + 5, 256));
[x, info] = tx_packet(psduBits, 24, [1 0 1 1 1 0 1]);
% The second symbol needs samples through dataStart+159; stop early.
[~, ok] = ofdm_demod(x(1:info.dataStart + 110), info.dataStart, 2, 0, p);
verifyFalse(testCase, ok);
end
