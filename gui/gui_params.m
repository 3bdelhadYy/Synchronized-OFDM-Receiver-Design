function info = gui_params(action, varargin)
%GUI_PARAMS Provide GUI defaults, labels, availability checks, and validation.
%   info = gui_params('defaults')       returns default UI control values.
%   info = gui_params('rates')          returns struct with values & labels.
%   info = gui_params('channels')       returns cell array of channel names.
%   info = gui_params('evm_limit',mbps) returns 802.11a Table 90 EVM limit (dB).
%   ok   = gui_params('has_func',name)  true if function exists on path.
%   v    = gui_params('validate',raw)   validates UI control struct and returns
%                                       struct with fields: ok, sim, cfg, errors.

switch lower(char(action))
    case 'defaults'
        cfg = default_rx_cfg();
        info = struct();
        info.mbps          = 12;
        info.lengthOctets  = 100;
        info.channel       = 'flat';
        info.snrDb         = 20;
        info.noNoise       = false;
        info.cfoKhz        = 0;
        info.nBefore       = 100;
        info.nAfter        = 100;
        info.seed          = 1;
        info.equalizer     = cfg.equalizer;
        info.pilotTracking = logical(cfg.pilotTracking);
        info.cpMode        = cfg.cpMode;
        info.stfThreshold  = cfg.stfThreshold;
        info.stfL          = cfg.stfL;

    case 'rates'
        vals = [6, 9, 12, 18, 24, 36, 48, 54];
        labels = cell(size(vals));
        for k = 1:numel(vals)
            if exist('rate_params', 'file') ~= 0
                r = rate_params(vals(k));
                labels{k} = sprintf('%d Mbit/s, %s %s', ...
                    r.mbps, r.modulation, r.codeRate);
            else
                labels{k} = fallback_rate_label(vals(k));
            end
        end
        info = struct('values', vals, 'labels', {labels});

    case 'channels'
        info = {'flat', 'short', 'medium', 'long', 'beyond_cp'};

    case 'cp_modes'
        info = {'off', 'first', 'multi'};

    case 'evm_limit'
        % IEEE 802.11a-1999 Table 90 relative constellation error limits (dB).
        mbps = varargin{1};
        switch mbps
            case 6,  info = -5;
            case 9,  info = -8;
            case 12, info = -10;
            case 18, info = -13;
            case 24, info = -16;
            case 36, info = -19;
            case 48, info = -22;
            case 54, info = -25;
            otherwise, info = NaN;
        end

    case 'has_func'
        name = char(varargin{1});
        % exist returns 2 (.m), 3 (.mex), 5 (built-in), or 6 (.p).
        info = any(exist(name, 'file') == [2, 3, 5, 6]) || ...
               exist(name, 'builtin') == 5;

    case 'validate'
        raw = varargin{1};
        info = validate_inputs(raw);

    otherwise
        error('ofdm:guiBadAction', 'Unknown gui_params action "%s".', char(action));
end
end

function cfg = default_rx_cfg()
if exist('rx_config', 'file') ~= 0
    cfg = rx_config();
else
    % Matches docs/CONTRACTS_RX.md defaults if config/ is not on path.
    cfg = struct('stfL', 64, 'stfThreshold', 0.3, 'stfMinRun', 32, ...
        'ltfMethod', 'firstpath', 'ltfThreshold', 0.2, 'ltfPathRatio', 0.3, ...
        'cpSearch', 4, 'backoff', 1, 'equalizer', 'mmse', ...
        'pilotTracking', true, 'cpMode', 'multi');
end
end

function lbl = fallback_rate_label(mbps)
switch mbps
    case 6,  lbl = '6 Mbit/s, BPSK 1/2';
    case 9,  lbl = '9 Mbit/s, BPSK 3/4';
    case 12, lbl = '12 Mbit/s, QPSK 1/2';
    case 18, lbl = '18 Mbit/s, QPSK 3/4';
    case 24, lbl = '24 Mbit/s, 16QAM 1/2';
    case 36, lbl = '36 Mbit/s, 16QAM 3/4';
    case 48, lbl = '48 Mbit/s, 64QAM 2/3';
    case 54, lbl = '54 Mbit/s, 64QAM 3/4';
    otherwise, lbl = sprintf('%d Mbit/s', mbps);
end
end

function out = validate_inputs(raw)
errors = struct( ...
    'lengthOctets', '', ...
    'snrDb',        '', ...
    'cfoKhz',       '', ...
    'nBefore',      '', ...
    'seed',         '', ...
    'stfThreshold', '', ...
    'stfL',         '');

ok = true;

if ~(isscalar(raw.lengthOctets) && isfinite(raw.lengthOctets) && ...
        raw.lengthOctets == floor(raw.lengthOctets) && ...
        raw.lengthOctets >= 1 && raw.lengthOctets <= 4095)
    errors.lengthOctets = 'Enter an integer from 1 to 4095 octets.';
    ok = false;
end

if ~raw.noNoise
    if ~(isscalar(raw.snrDb) && isfinite(raw.snrDb) && ...
            raw.snrDb >= -20 && raw.snrDb <= 80)
        errors.snrDb = 'Enter a finite SNR from -20 to 80 dB.';
        ok = false;
    end
end

if ~(isscalar(raw.cfoKhz) && isfinite(raw.cfoKhz) && ...
        abs(raw.cfoKhz) <= 1000)
    errors.cfoKhz = 'Enter a finite CFO between -1000 and 1000 kHz.';
    ok = false;
end

if ~(isscalar(raw.nBefore) && isfinite(raw.nBefore) && ...
        raw.nBefore == floor(raw.nBefore) && raw.nBefore >= 0 && ...
        raw.nBefore <= 10000)
    errors.nBefore = 'Enter an integer from 0 to 10000 samples.';
    ok = false;
end

if ~(isscalar(raw.seed) && isfinite(raw.seed) && ...
        raw.seed == floor(raw.seed) && raw.seed >= 0 && raw.seed <= 2^31 - 1)
    errors.seed = 'Enter a non-negative integer seed.';
    ok = false;
end

if ~(isscalar(raw.stfThreshold) && isfinite(raw.stfThreshold) && ...
        raw.stfThreshold > 0 && raw.stfThreshold <= 1)
    errors.stfThreshold = 'Enter a threshold in (0, 1].';
    ok = false;
end

if ~(isscalar(raw.stfL) && isfinite(raw.stfL) && ...
        raw.stfL == floor(raw.stfL) && raw.stfL >= 1 && raw.stfL <= 160)
    errors.stfL = 'Enter an integer window from 1 to 160 samples.';
    ok = false;
end

cfg = default_rx_cfg();
cfg.equalizer     = char(raw.equalizer);
cfg.pilotTracking = logical(raw.pilotTracking);
if isfield(raw, 'cpMode') && any(strcmpi(char(raw.cpMode), {'off', 'first', 'multi'}))
    cfg.cpMode = lower(char(raw.cpMode));
end
cfg.stfThreshold  = raw.stfThreshold;
cfg.stfL          = raw.stfL;

if raw.noNoise
    snrVal = Inf;
else
    snrVal = raw.snrDb;
end

sim = struct();
sim.mbps         = raw.mbps;
sim.lengthOctets = raw.lengthOctets;
sim.psduBits     = [];
sim.channel      = char(raw.channel);
sim.snrDb        = snrVal;
sim.cfoHz        = raw.cfoKhz * 1e3;
sim.nBefore      = raw.nBefore;
sim.nAfter       = 100;
sim.seed         = raw.seed;

out = struct('ok', ok, 'sim', sim, 'cfg', cfg, 'errors', errors);
end
