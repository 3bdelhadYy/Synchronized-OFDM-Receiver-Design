function res = demod_decode(res, cfg, p)
%DEMOD_DECODE Everything after synchronization: channel estimate to PSDU bits.
%   res = demod_decode(res,cfg,p)
%   Needs res.yFine (CFO-corrected samples) and res.ltf (ltf_timing result),
%   and fills H, noiseVar, cp, signalStart, signal, mbps, lengthOctets,
%   dataStart, Yraw, Xeq, g, v, phi, data, psduBits, ok and status.
%   The only timing input is res.ltf.ltf1Start. A caller with its own CP timing
%   (fixed point) puts it in res.cp; a finished res that is decoded again, for
%   example with a shifted ltf1Start, gets a new CP timing. Used by receiver and
%   receiver_fixed, so that the two differ only in synchronization and CFO.

decodedBefore = isfield(res,'signalStart') && ~isempty(res.signalStart);
if decodedBefore || ~isfield(res,'cp')
    res.cp = [];
end
[res.H,res.noiseVar,res.signalStart,res.signal,res.mbps,res.lengthOctets, ...
    res.dataStart,res.Yraw,res.Xeq,res.g,res.v,res.phi,res.data, ...
    res.psduBits] = deal([]);
res.ok = false;

% Channel estimate from the two LTF symbols.
[H,noiseVar,found] = estimate_channel(res.yFine,res.ltf.ltf1Start,cfg.backoff,p);
if ~found
    res.status = 'no_ltf';          % the LTF does not fit in the buffer
    return;
end
res.H = H;
res.noiseVar = noiseVar;

% CP timing: SIGNAL should start right after the two LTF symbols.
if isempty(res.cp)
    res.cp = time_from_cp(res.yFine,res.ltf.ltf1Start+2*p.Nfft,cfg,p);
end
% Never move the window later than the back-off: it would then take samples of
% the next symbol. Moving it earlier only goes further into the CP, which is
% safe. On multipath the CP metric does peak late, so this limit is needed.
tooLate = res.cp.offset-cfg.backoff;
if tooLate > 0
    res.cp.offset = cfg.backoff;
    res.cp.symStart = res.cp.symStart-tooLate;
end
res.signalStart = res.cp.symStart;

% The FFT window moved cp.offset samples away from where H was measured. That is
% a phase slope over the subcarriers, which must be removed before H applies.
k = [0:31, -32:-1].';               % signed subcarrier of each FFT row
slope = exp(-1i*2*pi*k*res.cp.offset/p.Nfft);

% SIGNAL field: always 6 Mbit/s, pilot polarity index 0.
[Y,complete] = ofdm_demod(res.yFine,res.signalStart,1,cfg.backoff,p);
if ~complete
    res.status = 'bad_signal';
    return;
end
[X,res.g,res.v] = equalize_symbols(Y.*slope,H,noiseVar,cfg.equalizer,p);
X = track_pilot_phase(X,res.g,res.v,0,cfg.pilotTracking,p);
bins = p.dataBins;
res.signal = decode_signal(X(bins),res.g(bins),res.v(bins),p);
if ~res.signal.ok
    res.status = 'bad_signal';
    return;
end
res.mbps = res.signal.mbps;
res.lengthOctets = res.signal.lengthOctets;

% DATA symbols: same H, window and tracking, pilot polarity from index 1.
res.dataStart = res.signalStart+p.Nsym;
[Y,complete] = ofdm_demod(res.yFine,res.dataStart,res.signal.Nsym,cfg.backoff,p);
if ~complete
    res.status = 'truncated';       % LENGTH asks for more samples than we have
    return;
end
res.Yraw = Y.*slope;
X = equalize_symbols(res.Yraw,H,noiseVar,cfg.equalizer,p);
[res.Xeq,res.phi] = track_pilot_phase(X,res.g,res.v,1,cfg.pilotTracking,p);

% Demap, deinterleave, depuncture, Viterbi, descramble.
res.data = decode_data(res.Xeq(bins,:),res.g(bins),res.v(bins), ...
    res.mbps,res.lengthOctets);
if ~res.data.ok
    res.status = 'bad_data';
    return;
end
res.psduBits = res.data.psduBits;
res.ok = true;
res.status = 'ok';
end

function s = time_from_cp(y,nominalStart,cfg,p)
% Choose how many symbols the CP metric averages over (cfg.cpMode). The number
% of DATA symbols is not known before SIGNAL is decoded, so 'multi' may run past
% the end of a short packet. The noise there can move the peak by a few samples;
% an earlier window stays inside the CP, and late moves are limited by the caller.
switch lower(cfg.cpMode)
    case 'off'                      % trust the LTF timing
        s = struct('offset',0,'offsets',[],'metric',[], ...
            'symStart',nominalStart,'nUsed',0,'valid',false);
    case 'first'                    % SIGNAL only
        s = cp_timing(y,nominalStart,1,cfg,p);
    case 'multi'                    % SIGNAL and up to 7 DATA symbols
        s = cp_timing(y,nominalStart,8,cfg,p);
    otherwise
        error('ofdm:badCpMode','cpMode must be ''off'', ''first'' or ''multi''.');
end
end
