function res = receiver(x, cfg, p)
%RECEIVER Receive one 802.11a packet: synchronize, demodulate and decode.
%   res = receiver(x,cfg,p)
%   x is the received signal at 20 MHz, cfg = rx_config(), p = ofdm_params().
%   res holds every intermediate result (see docs/CONTRACTS_SYS.md). Stages that
%   were not reached are []. res.status says where the chain stopped: 'ok',
%   'no_packet', 'no_ltf', 'bad_signal', 'truncated' or 'bad_data'.

x = x(:);
res = struct('ok',false,'status','no_packet','det',[],'cfoCoarse',[], ...
    'cfoFine',[],'cfoTotal',[],'yCoarse',[],'yFine',[],'ltf',[],'H',[], ...
    'noiseVar',[],'signal',[],'cp',[],'signalStart',[],'dataStart',[], ...
    'Yraw',[],'Xeq',[],'g',[],'v',[],'phi',[],'mbps',[], ...
    'lengthOctets',[],'data',[],'psduBits',[]);

% 1. Packet detection: the STF repeats every 16 samples, giving a plateau.
res.det = detect_packet(x,cfg,p);
if ~res.det.found
    return;
end

% 2. Coarse CFO from the same 16-sample correlation (range +-625 kHz).
res.cfoCoarse = estimate_coarse_cfo(res.det.P,res.det.cfoIdx,p);
res.yCoarse = correct_cfo(x,res.cfoCoarse,p.fs);

% 3. LTF timing. LTF1 is 192 samples after the packet start. The plateau begins
%    before that start or shortly after it, and ends before LTF1 even when noise
%    cuts it short, so LTF1 lies between these two limits.
searchRange = [res.det.plateauStart+64, res.det.plateauEnd+192];
res.ltf = ltf_timing(res.yCoarse,searchRange,cfg,p);
res.status = 'no_ltf';
if ~res.ltf.found
    return;
end

% 4. Fine CFO from the two LTF symbols, 64 samples apart.
cfoFine = estimate_fine_cfo(res.yCoarse,res.ltf.ltf1Start,p);
if isnan(cfoFine)                   % buffer ends inside the second LTF symbol
    return;
end
res.cfoFine = cfoFine;
res.cfoTotal = res.cfoCoarse+cfoFine;
res.yFine = correct_cfo(res.yCoarse,cfoFine,p.fs);

% 5. CP timing, channel estimate, equalizer, tracking and decoding.
res = demod_decode(res,cfg,p);
end
