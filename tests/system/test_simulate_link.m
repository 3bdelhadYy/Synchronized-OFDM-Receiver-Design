function tests = test_simulate_link
%TEST_SIMULATE_LINK Contract tests for experiments/simulate_link.
%   Determinism from sim.seed, isolation from the global RNG, forwarding
%   of given PSDU bits, and exact recomputation of the m metrics from the
%   returned x, info, y, truth and res fields.
tests = functiontests(localfunctions);
end

function test_same_seed_identical_another_seed_different(testCase)
cfg = rx_config();
sim = base_sim();
sim.mbps = 24;
sim.snrDb = 22;
sim.cfoHz = 50e3;
sim.nBefore = 37;
sim.seed = 101;

out1 = simulate_link(sim, cfg);
out2 = simulate_link(sim, cfg);
verifyTrue(testCase, isequaln(out1, out2), ...
    'the same sim.seed must give identical complete results');

sim.seed = 102;
out3 = simulate_link(sim, cfg);
verifyFalse(testCase, isequaln(out1.x, out3.x), ...
    'a different seed must change the transmitted payload/scrambler waveform');
verifyFalse(testCase, isequaln(out1.y, out3.y), ...
    'a different seed must change the noisy received waveform');
end

function test_global_random_stream_unchanged(testCase)
oldState = rng;
restore = onCleanup(@() rng(oldState));
rng(24680, 'twister');
before = rng;

cfg = rx_config();
sim = base_sim();
sim.mbps = 12;
sim.snrDb = 20;
sim.cfoHz = -50e3;
sim.nBefore = 100;
sim.seed = 202;
out = simulate_link(sim, cfg);
verifyTrue(testCase, ~out.m.lost, 'reference simulation should receive correctly');

after = rng;
verifyTrue(testCase, isequaln(before, after), ...
    'simulate_link must not modify the global random stream');
end

function test_given_psdu_bits_are_sent(testCase)
cfg = rx_config();
sim = base_sim();
sim.mbps = 36;
sim.lengthOctets = 37;
sim.psduBits = octets_to_bits(mod((0:36)' * 29 + 1, 256));
sim.snrDb = Inf;
sim.seed = 303;

out = simulate_link(sim, cfg);
bits = sim.psduBits(:);
verifyEqual(testCase, out.info.psduBits, bits);
verifyEqual(testCase, out.info.lengthOctets, 37);
verifyEqual(testCase, out.info.rate, 36);
verifyEqual(testCase, out.res.psduBits, bits);
verifyEqual(testCase, out.m.bitErrors, 0);
verifyFalse(testCase, out.m.lost);

[xExpected, infoExpected] = tx_packet(bits, sim.mbps, out.info.seed);
verifyTrue(testCase, isequaln(out.x, xExpected), ...
    'x must be tx_packet of the supplied psduBits');
verifyEqual(testCase, out.info, infoExpected);
end

function test_m_fields_recomputed_exactly(testCase)
cfg = rx_config();
p = ofdm_params();

cases = {};
% clean received packet
c = base_sim();
c.mbps = 24; c.lengthOctets = 80; c.snrDb = Inf; c.seed = 4101;
cases{end + 1} = c;
% noisy multipath with timing and CFO, expected received
c = base_sim();
c.mbps = 12; c.lengthOctets = 100; c.channel = 'medium';
c.snrDb = 20; c.cfoHz = -50e3; c.nBefore = 37; c.seed = 4102;
cases{end + 1} = c;
% low-SNR packet with errors while the chain still reports ok
c = base_sim();
c.mbps = 54; c.lengthOctets = 100; c.snrDb = 10; c.seed = 4103;
cases{end + 1} = c;
% beyond coarse range: wrapped and reported lost
c = base_sim();
c.mbps = 12; c.lengthOctets = 100; c.snrDb = Inf; c.cfoHz = 640e3; c.seed = 4104;
cases{end + 1} = c;

anyLost = false;
anyReceived = false;
for k = 1:numel(cases)
    out = simulate_link(cases{k}, cfg);
    verifyValidOut(testCase, out);
    exp = recompute_m(out, p);
    check_m(testCase, out.m, exp, k);
    anyLost = anyLost || exp.lost;
    anyReceived = anyReceived || ~exp.lost;
end

% The fixed cases must cover both branches; this is deterministic, not a
% statistical threshold. Lost checks NaN fields, received checks real ones.
verifyTrue(testCase, anyLost, 'm recomputation cases must include a lost packet');
verifyTrue(testCase, anyReceived, 'm recomputation cases must include a received packet');
end

% ---------- helpers ----------

function sim = base_sim()
sim = struct();
sim.mbps = 12;
sim.lengthOctets = 100;
sim.psduBits = [];
sim.channel = 'flat';
sim.snrDb = 20;
sim.cfoHz = 0;
sim.nBefore = 100;
sim.nAfter = 100;
sim.seed = 1;
end

function verifyValidOut(testCase, out)
requiredOut = {'sim', 'x', 'info', 'y', 'truth', 'res', 'm'};
for k = 1:numel(requiredOut)
    verifyTrue(testCase, isfield(out, requiredOut{k}), ...
        sprintf('simulate_link output missing %s', requiredOut{k}));
end
requiredM = {'detected', 'lost', 'cfoErrHz', 'timingErr', 'nBits', ...
    'bitErrors', 'ber', 'packetError', 'evmDb'};
for k = 1:numel(requiredM)
    verifyTrue(testCase, isfield(out.m, requiredM{k}), ...
        sprintf('simulate_link m missing %s', requiredM{k}));
end
end

function exp = recompute_m(out, p)
info = out.info;
res = out.res;
truth = out.truth;

exp = struct();
exp.detected = logical(res.det.found);

% lost: status is not ok, or decoded length/rate differs from the sent packet
statusOk = ischar(res.status) && strcmp(res.status, 'ok');
sameRate = ~isempty(res.mbps) && isequal(double(res.mbps), double(info.rate));
sameLength = ~isempty(res.lengthOctets) && ...
    isequal(double(res.lengthOctets), double(info.lengthOctets));
exp.lost = ~(statusOk && sameRate && sameLength);

if isempty(res.cfoTotal)
    exp.cfoErrHz = NaN;
else
    exp.cfoErrHz = res.cfoTotal - truth.cfoHz;
end

if isempty(res.ltf) || ~isstruct(res.ltf) || ~isfield(res.ltf, 'ltf1Start') || ...
        isempty(res.ltf.ltf1Start)
    exp.timingErr = NaN;
else
    exp.timingErr = res.ltf.ltf1Start - truth.ltf1Start;
end

exp.nBits = numel(info.psduBits);
if exp.lost
    exp.bitErrors = NaN;
else
    exp.bitErrors = sum(res.psduBits(:) ~= info.psduBits(:));
end
exp.ber = exp.bitErrors / exp.nBits;
exp.packetError = exp.lost || exp.bitErrors > 0;

if exp.lost
    exp.evmDb = NaN;
else
    err = res.Xeq(p.dataBins, :) ./ res.g(p.dataBins) - info.dataSyms;
    exp.evmDb = 10 * log10(mean(abs(err(:)).^2));
end
end

function check_m(testCase, actual, exp, caseIdx)
label = sprintf('case %d', caseIdx);
verifyTrue(testCase, isequal(logical(actual.detected), exp.detected), ...
    sprintf('%s m.detected', label));
verifyTrue(testCase, isequal(logical(actual.lost), exp.lost), ...
    sprintf('%s m.lost', label));
verifyTrue(testCase, isequaln(actual.cfoErrHz, exp.cfoErrHz), ...
    sprintf('%s m.cfoErrHz expected %.17g got %.17g', label, exp.cfoErrHz, actual.cfoErrHz));
verifyTrue(testCase, isequaln(actual.timingErr, exp.timingErr), ...
    sprintf('%s m.timingErr expected %.17g got %.17g', label, exp.timingErr, actual.timingErr));
verifyTrue(testCase, isequaln(actual.nBits, exp.nBits), ...
    sprintf('%s m.nBits', label));
verifyTrue(testCase, isequaln(actual.bitErrors, exp.bitErrors), ...
    sprintf('%s m.bitErrors expected %.17g got %.17g', label, exp.bitErrors, actual.bitErrors));
verifyTrue(testCase, isequaln(actual.ber, exp.ber), ...
    sprintf('%s m.ber expected %.17g got %.17g', label, exp.ber, actual.ber));
verifyTrue(testCase, isequal(logical(actual.packetError), exp.packetError), ...
    sprintf('%s m.packetError', label));
if exp.lost
    verifyTrue(testCase, isnan(actual.evmDb), sprintf('%s lost m.evmDb must be NaN', label));
else
    % Same formula; tiny tolerance covers only floating reduction order.
    verifyEqual(testCase, actual.evmDb, exp.evmDb, 'AbsTol', 1e-10, ...
        sprintf('%s m.evmDb', label));
end
end
