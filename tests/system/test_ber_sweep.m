function tests = test_ber_sweep
%TEST_BER_SWEEP Contract tests for experiments/ber_sweep.
%   Checks count identities against simulate_link, max/min stopping rules,
%   zero-error upper bounds, monotone BER, progress cancellation, prefix
%   seed stability, and independence from the global random stream.
tests = functiontests(localfunctions);
end

function test_clean_counts_bits_and_zero_error_bounds(testCase)
sim = sweep_sim(12, 10, 'flat', 0);
opts = opts_default();
opts.seed = 31;
opts.maxPackets = 5;
opts.minErrors = 100;
snrList = Inf;

b = ber_sweep(sim, snrList, rx_config(), opts);
verify_sweep_struct(testCase, b, snrList);

% Separate simulate_link statistics: clean packets are received with
% exactly lengthOctets*8 PSDU bits and zero bit errors.
ref = simulate_link(ref_sim(sim, Inf), rx_config());
verifyFalse(testCase, ref.m.lost);
verifyEqual(testCase, ref.m.bitErrors, 0);
verifyEqual(testCase, ref.m.nBits, 80);

verifyEqual(testCase, b.snrDb, snrList(:));
verifyEqual(testCase, b.nPackets, 5);
verifyEqual(testCase, b.nLost, 0);
verifyEqual(testCase, b.nPacketErrors, 0);
verifyEqual(testCase, b.nBits, 5 * ref.m.nBits);
verifyEqual(testCase, b.nErrors, 0);
verifyEqual(testCase, b.ber, 0);
verifyEqual(testCase, b.per, 0);

% The contract fixes the zero-error 95% upper bound as 1 - 0.05^(1/n).
expectedBerUpper = 1 - 0.05^(1 / b.nBits);
expectedPerUpper = 1 - 0.05^(1 / b.nPackets);
verifyEqual(testCase, b.berUpper95, expectedBerUpper, 'AbsTol', 1e-13);
verifyEqual(testCase, b.perUpper95, expectedPerUpper, 'AbsTol', 1e-13);
end

function test_lost_packets_count_in_per(testCase)
sim = sweep_sim(12, 10, 'flat', 640e3);
opts = opts_default();
opts.seed = 32;
opts.maxPackets = 4;
opts.minErrors = 100;
snrList = Inf;

b = ber_sweep(sim, snrList, rx_config(), opts);
verify_sweep_struct(testCase, b, snrList);

% Same configuration in simulate_link is reported lost with no received bits.
ref = simulate_link(ref_sim(sim, Inf), rx_config());
verifyTrue(testCase, ref.m.lost);
verifyTrue(testCase, isnan(ref.m.bitErrors));

verifyEqual(testCase, b.nPackets, 4);
verifyEqual(testCase, b.nLost, 4);
verifyEqual(testCase, b.nPacketErrors, 0);
verifyEqual(testCase, b.nBits, 0);
verifyEqual(testCase, b.nErrors, 0);
% Lost packets must count as packet errors in per.
verifyEqual(testCase, b.per, 1);
end

function test_min_errors_stops_point_early(testCase)
sim = sweep_sim(54, 100, 'beyond_cp', 0);
opts = opts_default();
opts.seed = 33;
opts.maxPackets = 20;
opts.minErrors = 1;
snrList = Inf;

% Beyond-CP ISI at 54 Mbit/s produces received packets with bit errors.
ref = simulate_link(ref_sim(sim, Inf), rx_config());
verifyFalse(testCase, ref.m.lost);
verifyEqual(testCase, ref.m.nBits, 800);
verifyGreaterThan(testCase, ref.m.bitErrors, 0);

b = ber_sweep(sim, snrList, rx_config(), opts);
verify_sweep_struct(testCase, b, snrList);
verifyLessThan(testCase, b.nPackets, opts.maxPackets);
verifyGreaterThanOrEqual(testCase, b.nErrors, opts.minErrors);
verifyEqual(testCase, b.nBits, b.nPackets * ref.m.nBits);
verifyGreaterThanOrEqual(testCase, b.nErrors, b.nPacketErrors);
verifyGreaterThanOrEqual(testCase, b.nPacketErrors, 1);
verifyEqual(testCase, b.ber, b.nErrors / b.nBits, 'AbsTol', 1e-15);
verifyEqual(testCase, b.per, ...
    (b.nLost + b.nPacketErrors) / b.nPackets, 'AbsTol', 1e-15);
end

function test_ber_falls_with_snr(testCase)
sim = sweep_sim(54, 100, 'flat', 0);
opts = opts_default();
opts.seed = 34;
opts.minErrors = 100000; % above maxPackets*nBits, so maxPackets governs
opts.maxPackets = trial_count(40, 100);
snrList = [12 18 24 30];

b = ber_sweep(sim, snrList, rx_config(), opts);
verify_sweep_struct(testCase, b, snrList);

% Each point is capped by maxPackets; nBits/nPacketErrors identities come
% from received packets and m.packetError semantics.
for k = 1:numel(snrList)
    verifyEqual(testCase, b.nPackets(k), opts.maxPackets);
    verifyEqual(testCase, b.nBits(k), ...
        (b.nPackets(k) - b.nLost(k)) * 800);
    verifyLessThanOrEqual(testCase, b.nErrors(k), b.nBits(k));
    verifyLessThanOrEqual(testCase, b.nPacketErrors(k), ...
        b.nPackets(k) - b.nLost(k));
    if b.nErrors(k) > 0
        verifyGreaterThanOrEqual(testCase, b.nPacketErrors(k), 1);
    end
    verifyEqual(testCase, b.ber(k), b.nErrors(k) / b.nBits(k), 'AbsTol', 1e-15);
    verifyEqual(testCase, b.per(k), ...
        (b.nLost(k) + b.nPacketErrors(k)) / b.nPackets(k), 'AbsTol', 1e-15);
end

% 40 packets = 32000 PSDU bits in quick mode and 100 packets = 80000 in
% full mode; the four SNR points are far apart so the expected drop is
% much larger than binomial scatter, and a zero-error plateau is allowed.
for k = 1:numel(snrList) - 1
    verifyLessThanOrEqual(testCase, b.ber(k + 1), b.ber(k), ...
        sprintf('BER did not fall from %g to %g dB', snrList(k), snrList(k + 1)));
end
verifyLessThan(testCase, b.ber(end), b.ber(1));
end

function test_progress_cancel_and_split_prefix(testCase)
sim = sweep_sim(12, 10, 'flat', 0);
opts = opts_default();
opts.seed = 35;
opts.minErrors = 100000;
opts.maxPackets = 6;
snrList = 12;

% Prefix: a run with maxPackets=3 must match the first 3-packet state of a
% longer run because packet seeds depend only on (seed,k,n), not maxPackets.
snapshot = [];
function stop = capture(b, k, nPackets) %#ok<INUSD>
    stop = false;
    if b.nPackets == 3 && isempty(snapshot)
        snapshot = b;
    end
end

bLong = ber_sweep(sim, snrList, rx_config(), opts, @capture);
optsShort = opts;
optsShort.maxPackets = 3;
bShort = ber_sweep(sim, snrList, rx_config(), optsShort);
verify_sweep_struct(testCase, bLong, snrList);
verify_sweep_struct(testCase, bShort, snrList);
verifyFalse(testCase, isempty(snapshot), 'progressFcn was not called through 3 packets');
verifyTrue(testCase, isequaln(snapshot, bShort), ...
    'first 3 packets must be identical across maxPackets splits');

% Repeat gives identical aggregate output.
bRepeat = ber_sweep(sim, snrList, rx_config(), opts);
verifyTrue(testCase, isequaln(bLong, bRepeat), ...
    'same opts.seed and inputs must repeat identically');

% Cancel: return true at two completed packets and stop far before maxPackets.
cancelCalls = 0;
function stop = cancelAfterTwo(b, k, nPackets) %#ok<INUSD>
    cancelCalls = cancelCalls + 1;
    stop = b.nPackets >= 2;
end
optsCancel = opts;
optsCancel.maxPackets = 50;
bCancel = ber_sweep(sim, snrList, rx_config(), optsCancel, @cancelAfterTwo);
verify_sweep_struct(testCase, bCancel, snrList);
verifyTrue(testCase, bCancel.cancelled, 'progressFcn cancellation must set cancelled');
verifyLessThan(testCase, bCancel.nPackets, optsCancel.maxPackets);
verifyGreaterThanOrEqual(testCase, bCancel.nPackets, 2);
verifyGreaterThan(testCase, cancelCalls, 0);
end

function test_results_ignore_global_random_stream(testCase)
oldState = rng;
restore = onCleanup(@() rng(oldState));

sim = sweep_sim(12, 10, 'flat', 0);
opts = opts_default();
opts.seed = 36;
opts.minErrors = 100000;
opts.maxPackets = 3;
snrList = [12 20];

rng(1111, 'twister');
before1 = rng;
b1 = ber_sweep(sim, snrList, rx_config(), opts);
after1 = rng;
verifyTrue(testCase, isequaln(before1, after1), ...
    'ber_sweep must leave the global random stream unchanged');

rng(2222, 'twister');
before2 = rng;
b2 = ber_sweep(sim, snrList, rx_config(), opts);
after2 = rng;
verifyTrue(testCase, isequaln(before2, after2), ...
    'ber_sweep must leave the global random stream unchanged');
verifyTrue(testCase, isequaln(b1, b2), ...
    'ber_sweep results must not depend on the global random stream');
end

% ---------- helpers ----------

function sim = sweep_sim(mbps, lengthOctets, channel, cfoHz)
sim = struct();
sim.mbps = mbps;
sim.lengthOctets = lengthOctets;
sim.psduBits = [];
sim.channel = channel;
sim.snrDb = 20;
sim.cfoHz = cfoHz;
sim.nBefore = 100;
sim.nAfter = 100;
sim.seed = 1;
end

function sim = ref_sim(sim, snrDb)
sim.snrDb = snrDb;
sim.seed = 999;
end

function opts = opts_default()
opts = struct('minErrors', 100, 'maxPackets', 200, 'seed', 1);
end

function n = trial_count(quickN, fullN)
if strcmpi(getenv('OFDM_TEST_MODE'), 'full')
    n = fullN;
else
    n = quickN;
end
end

function verify_sweep_struct(testCase, b, snrList)
required = {'snrDb', 'nPackets', 'nLost', 'nPacketErrors', ...
    'nBits', 'nErrors', 'ber', 'berUpper95', 'per', 'perUpper95', 'cancelled'};
for k = 1:numel(required)
    verifyTrue(testCase, isfield(b, required{k}), ...
        sprintf('ber_sweep result missing field %s', required{k}));
end
numericFields = {'snrDb', 'nPackets', 'nLost', 'nPacketErrors', ...
    'nBits', 'nErrors', 'ber', 'berUpper95', 'per', 'perUpper95'};
for k = 1:numel(numericFields)
    v = b.(numericFields{k});
    verifyTrue(testCase, iscolumn(v), ...
        sprintf('ber_sweep %s must be a column vector', numericFields{k}));
    verifyEqual(testCase, numel(v), numel(snrList), ...
        sprintf('ber_sweep %s length', numericFields{k}));
end
verifyTrue(testCase, isscalar(b.cancelled), 'cancelled must be scalar');
end
