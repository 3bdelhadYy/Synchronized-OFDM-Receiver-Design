function tests = test_system_failures
%TEST_SYSTEM_FAILURES Receiver safety and status contract on invalid inputs.
%   Noise-only, empty, zero, constant, and truncated packets must never
%   raise an error; every contract field exists, ok is false, the status is
%   sensible, and no output contains NaN.
tests = functiontests(localfunctions);
end

function test_failure_inputs_never_raise(testCase)
p = ofdm_params();
cfg = rx_config();
cfg.cpMode = 'multi';

% Deterministic valid packet used as the source of truncated inputs.
psduBits = octets_to_bits(mod((0:99)' * 37 + 9, 256));
[xFull, info] = tx_packet(psduBits, 12, [1 0 1 1 1 0 1]);

stream = RandStream('mt19937ar', 'Seed', 98765);
nNoise = 1600;
noise = (randn(stream, nNoise, 1) + 1i * randn(stream, nNoise, 1)) / sqrt(2);

cases = {};
expected = {};
cases{end + 1} = noise;
expected{end + 1} = {'no_packet'};
cases{end + 1} = complex(zeros(0, 1));
expected{end + 1} = {'no_packet'};
cases{end + 1} = zeros(1200, 1);
expected{end + 1} = {'no_packet'};
cases{end + 1} = ones(1200, 1);
expected{end + 1} = {'no_ltf', 'no_packet', 'bad_signal'};
% A cut after n STF samples gives a plateau run of n - 79 (L = 64, lag 16).
cases{end + 1} = xFull(1:90);                  % run 11 < stfMinRun 16
expected{end + 1} = {'no_packet'};
cases{end + 1} = xFull(1:120);                 % inside STF, run 41: detected, no LTF
expected{end + 1} = {'no_ltf'};
cases{end + 1} = xFull(1:200);                 % inside LTF, preamble incomplete
expected{end + 1} = {'no_packet', 'no_ltf'};
cases{end + 1} = xFull(1:info.signalStart + 39); % cut inside SIGNAL
expected{end + 1} = {'bad_signal', 'truncated'};
cases{end + 1} = xFull(1:info.dataStart + 120);  % valid SIGNAL, data cut short
expected{end + 1} = {'truncated'};

names = {'noise-only', 'empty', 'all-zeros', 'constant', ...
    'preamble-cut-STF-short', 'preamble-cut-STF', 'preamble-cut-LTF', 'SIGNAL-cut', 'data-cut'};
statuses = cell(1, numel(cases));
okFlags = false(1, numel(cases));

for k = 1:numel(cases)
    try
        res = receiver(cases{k}, cfg, p);
    catch err
        verifyTrue(testCase, false, sprintf('%s raised %s: %s', ...
            names{k}, err.identifier, err.message));
        continue;
    end
    verify_valid_result(testCase, res);
    verify_no_nan(testCase, res, names{k});

    statuses{k} = res.status;
    okFlags(k) = logical(res.ok);
    verifyFalse(testCase, res.ok, sprintf('%s must not be ok', names{k}));
    verifyTrue(testCase, ischar(res.status) || isstring(res.status), ...
        sprintf('%s status must be text', names{k}));
    verifyTrue(testCase, any(strcmp(res.status, expected{k})), ...
        sprintf('%s returned status %s, expected one of %s', names{k}, ...
        char(res.status), strjoin(expected{k}, '/')));
end

fprintf('FAIL inputs: statuses %s | ok all false: %d\n', ...
    strjoin(cellfun(@char, statuses, 'UniformOutput', false), ','), all(~okFlags));
end

% ---------- helpers ----------

function verify_valid_result(testCase, res)
requiredRes = {'ok', 'status', 'det', 'cfoCoarse', 'cfoFine', 'cfoTotal', ...
    'yCoarse', 'yFine', 'ltf', 'H', 'noiseVar', 'signal', 'cp', ...
    'signalStart', 'dataStart', 'Yraw', 'Xeq', 'g', 'v', 'phi', ...
    'mbps', 'lengthOctets', 'data', 'psduBits'};
for k = 1:numel(requiredRes)
    verifyTrue(testCase, isfield(res, requiredRes{k}), ...
        sprintf('receiver result missing field %s', requiredRes{k}));
end
end

function verify_no_nan(testCase, value, label)
if isnumeric(value)
    verifyFalse(testCase, any(isnan(value(:))), ...
        sprintf('%s contains NaN', label));
elseif isstruct(value)
    names = fieldnames(value);
    for j = 1:numel(value)
        for k = 1:numel(names)
            verify_no_nan(testCase, value(j).(names{k}), ...
                sprintf('%s(%d).%s', label, j, names{k}));
        end
    end
elseif iscell(value)
    for k = 1:numel(value)
        verify_no_nan(testCase, value{k}, sprintf('%s{%d}', label, k));
    end
end
end
