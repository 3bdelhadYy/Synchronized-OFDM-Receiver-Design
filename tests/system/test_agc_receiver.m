function tests = test_agc_receiver
%TEST_AGC_RECEIVER The receiver behind the AGC (docs/AGC.md).
%   Every packet is made by simulate_link; its own result (no AGC, no
%   converter, floating point) is the reference "good level" receiver.
tests = functiontests(localfunctions);
end

function test_receiver_with_agc_over_input_levels(testCase)
% At least 95 % error-free: with 40 packets (200 in full mode) and a true
% success rate of 99 %, falling below the limit has a probability under 1 %.
% Synchronization must not be worse than without AGC on the same packets. The
% standard error of an RMS value from N samples is about 1/sqrt(2N), so the CFO
% limit is 3 standard errors: rms <= (1 + 3/sqrt(2N)) * reference. The mean
% timing error may grow by 0.25 sample, a quarter of the smallest step.
n = pick(40, 200);
levels = [-60 -30 0];
for mbps = [12 36]
    for chName = {'flat', 'medium'}
        good = zeros(size(levels));
        goodRef = 0;
        cfoErr = NaN(n, numel(levels));
        timeErr = NaN(n, numel(levels));
        cfoRef = NaN(n, 1);
        timeRef = NaN(n, 1);
        for t = 1:n
            out = one_packet(mbps, chName{1}, 20, 200e3, 7000 + 10*mbps + t);
            goodRef = goodRef + error_free(out.res, out);
            cfoRef(t) = out.m.cfoErrHz;
            timeRef(t) = out.m.timingErr;
            for k = 1:numel(levels)
                res = receiver(agc(at_level(out, levels(k)), agc_config()), ...
                    rx_config(), ofdm_params());
                good(k) = good(k) + error_free(res, out);
                if ~isempty(res.cfoTotal)
                    cfoErr(t,k) = res.cfoTotal - out.truth.cfoHz;
                end
                if ~isempty(res.ltf) && ~isempty(res.ltf.ltf1Start)
                    timeErr(t,k) = res.ltf.ltf1Start - out.truth.ltf1Start;
                end
            end
        end
        for k = 1:numel(levels)
            id = sprintf('%d Mbit/s, %s, %d dBFS', mbps, chName{1}, levels(k));
            fprintf(['%s: %d/%d error-free (no AGC %d), CFO rms %.0f Hz (%.0f), ', ...
                'mean |timing| %.2f (%.2f)\n'], id, good(k), n, goodRef, ...
                rms(cfoErr(:,k)), rms(cfoRef), mean(abs(timeErr(:,k))), mean(abs(timeRef)));
            verifyGreaterThanOrEqual(testCase, good(k), ceil(0.95*n), id);
            verifyTrue(testCase, all(isfinite(cfoErr(:,k))), id);
            verifyLessThanOrEqual(testCase, rms(cfoErr(:,k)), ...
                (1 + 3/sqrt(2*n)) * rms(cfoRef), id);
            verifyLessThanOrEqual(testCase, mean(abs(timeErr(:,k))), ...
                mean(abs(timeRef)) + 0.25, id);
        end
    end
end
end

function test_10_bit_converter_needs_agc_at_low_level(testCase)
% At -60 dBFS the RMS of I or Q is 0.36 LSB of a 10-bit converter: AGC.md
% reports 0 of 100 without AGC and 100 of 100 with it. Limits of 5 % and 95 %
% keep the same margin on both sides.
n = pick(20, 100);
cases = {12, 'flat'; 36, 'flat'; 12, 'medium'};
for c = 1:size(cases, 1)
    nPlain = 0;
    nAgc = 0;
    for t = 1:n
        out = one_packet(cases{c,1}, cases{c,2}, 20, 200e3, 8000 + 100*c + t);
        y = at_level(out, -60);
        res = receiver(converter(y, 10), rx_config(), ofdm_params());
        nPlain = nPlain + error_free(res, out);
        res = receiver(converter(agc(y, agc_config()), 10), rx_config(), ofdm_params());
        nAgc = nAgc + error_free(res, out);
    end
    id = sprintf('%d Mbit/s, %s: without AGC %d/%d, with AGC %d/%d', ...
        cases{c,1}, cases{c,2}, nPlain, n, nAgc, n);
    fprintf('10-bit, -60 dBFS, %s\n', id);
    verifyLessThanOrEqual(testCase, nPlain, floor(0.05*n), id);
    verifyGreaterThanOrEqual(testCase, nAgc, ceil(0.95*n), id);
end
end

function test_second_packet_after_release(testCase)
% AGC.md: the second of two packets was received 50 of 50 times for these level
% pairs and gaps. Noise is 20 dB below the weaker packet.
n = pick(5, 50);
pairs = [0 -40; -40 0; -20 -23; -20 -30];
for k = 1:size(pairs, 1)
    for gap = [100 400]
        good = 0;
        for t = 1:n
            a = one_packet(12, 'flat', Inf, 0, 9000 + 100*k + t);
            b = one_packet(12, 'flat', Inf, 0, 9500 + 100*k + t);
            pa = a.x * 10^(pairs(k,1)/20) / sqrt(mean(abs(a.x).^2));
            pb = b.x * 10^(pairs(k,2)/20) / sqrt(mean(abs(b.x).^2));
            x = [zeros(400 + mod(t, 16), 1); pa; zeros(gap, 1); pb; zeros(200, 1)];
            start2 = 400 + mod(t, 16) + numel(pa) + gap + 1;
            s = RandStream('mt19937ar', 'Seed', 100*k + 10000*gap + t);
            w = complex(randn(s, size(x)), randn(s, size(x))) / sqrt(2);
            y = agc(x + 10^((min(pairs(k,:)) - 20)/20) * w, agc_config());
            res = receiver(y(start2 - 60:end), rx_config(), ofdm_params());
            good = good + error_free(res, b);
        end
        verifyGreaterThanOrEqual(testCase, good, ceil(0.95*n), ...
            sprintf('levels %d then %d dBFS, gap %d: %d/%d', ...
            pairs(k,1), pairs(k,2), gap, good, n));
    end
end
end

% ---------- helpers ----------

function out = one_packet(mbps, channel, snrDb, cfoHz, seed)
sim = struct('mbps', mbps, 'lengthOctets', 100, 'channel', channel, ...
    'snrDb', snrDb, 'cfoHz', cfoHz, 'nBefore', 400 + mod(seed, 16), ...
    'nAfter', 100, 'seed', seed);
out = simulate_link(sim, rx_config());
end

function y = at_level(out, levelDb)
% Scale the received buffer so that the packet (without noise) is at levelDb.
y = out.y * 10^(levelDb/20) / sqrt(out.truth.sigPower);
end

function y = converter(x, bits)
% Independent model of an I/Q converter with full scale 1.
top = 2^(bits - 1);
q = @(v) min(max(round(v*top), -top), top - 1) / top;
y = complex(q(real(x)), q(imag(x)));
end

function ok = error_free(res, out)
ok = strcmp(res.status, 'ok') && numel(res.psduBits) == numel(out.info.psduBits) ...
    && all(res.psduBits == out.info.psduBits);
end

function v = pick(quickValue, fullValue)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    v = fullValue;
else
    v = quickValue;
end
end
