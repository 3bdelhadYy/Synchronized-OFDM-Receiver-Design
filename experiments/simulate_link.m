function out = simulate_link(sim, cfg)
%SIMULATE_LINK Send one packet through transmitter, channel and receiver.
%   out = simulate_link(sim,cfg)
%   sim fields (defaults): mbps (12), lengthOctets (100), psduBits ([] means
%   random), channel ('flat'), snrDb (20), cfoHz (0), nBefore (100), nAfter
%   (100), seed (1). seed is an integer below 2^32, or [seed k n] as used by
%   ber_sweep for packet n of SNR point k.
%   out fields: sim, x, info, y, truth, res and the measurements m.

defaults = struct('mbps',12,'lengthOctets',100,'psduBits',[],'channel','flat', ...
    'snrDb',20,'cfoHz',0,'nBefore',100,'nAfter',100,'seed',1);
if nargin < 1
    sim = struct();
end
if nargin < 2
    cfg = rx_config();
end
for name = fieldnames(defaults).'
    if ~isfield(sim,name{1})
        sim.(name{1}) = defaults.(name{1});
    end
end
p = ofdm_params();

% Payload, scrambler seed and noise come from separate streams, so changing one
% setting (for example the length) does not reshuffle the others. None of them
% is the global stream.
if isempty(sim.psduBits)
    psdu = double(rand(local_stream(sim.seed,1),8*sim.lengthOctets,1) > 0.5);
else
    psdu = sim.psduBits(:);
    sim.lengthOctets = numel(psdu)/8;
end
scramblerSeed = bitget(randi(local_stream(sim.seed,2),127),1:7);   % never zero

[x,info] = tx_packet(psdu,sim.mbps,scramblerSeed);
channel = struct('h',channel_profiles(sim.channel),'nBefore',sim.nBefore, ...
    'nAfter',sim.nAfter,'cfoHz',sim.cfoHz,'snrDb',sim.snrDb,'fs',p.fs, ...
    'stream',local_stream(sim.seed,3));
[y,truth] = run_channel(x,channel);
res = receiver(y,cfg,p);

out = struct('sim',sim,'x',x,'info',info,'y',y,'truth',truth,'res',res, ...
    'm',measure(res,info,truth,p));
end

function m = measure(res,info,truth,p)
% Compare the receiver result with what was really sent.
m = struct('detected',res.det.found,'lost',true,'cfoErrHz',NaN,'timingErr',NaN, ...
    'nBits',numel(info.psduBits),'bitErrors',NaN,'ber',NaN, ...
    'packetError',true,'evmDb',NaN);
if ~isempty(res.cfoTotal)
    m.cfoErrHz = res.cfoTotal-truth.cfoHz;
end
if ~isempty(res.ltf) && ~isempty(res.ltf.ltf1Start)
    m.timingErr = res.ltf.ltf1Start-truth.ltf1Start;
end
% A wrong rate or length gives no comparable bits: the packet is lost.
m.lost = ~strcmp(res.status,'ok') || res.mbps ~= info.rate || ...
    res.lengthOctets ~= info.lengthOctets;
if m.lost
    return;
end
m.bitErrors = sum(res.psduBits ~= info.psduBits);
m.ber = m.bitErrors/m.nBits;
m.packetError = m.bitErrors > 0;
% EVM against the sent symbols, with the equalizer bias g removed.
err = res.Xeq(p.dataBins,:)./res.g(p.dataBins)-info.dataSyms;
m.evmDb = 10*log10(mean(abs(err(:)).^2));
end

function s = local_stream(seed,kind)
% mrg32k3a has independent substreams, so every (seed, k, n, kind) has its own
% numbers: no two packets of a sweep can share noise.
seed(end+1:3) = 0;
s = RandStream('mrg32k3a','Seed',seed(1));
s.Substream = (seed(2)*2^24+seed(3))*4+kind;
end
