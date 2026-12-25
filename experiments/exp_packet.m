function [y, info, truth] = exp_packet(spec, seed, n)
%EXP_PACKET Packet number n of a condition: the same (seed,n) is the same packet.
%   [y,info,truth] = exp_packet(spec,seed,n)
%   spec fields (defaults): mbps (12), octets (100), channel ('flat'), snrDb
%   (20), cfoMaxHz (200e3, CFO uniform in +-cfoMaxHz), cfoHz ([] = random),
%   nBefore ([50 300], uniform integer), nAfter (100). Payload, scrambler seed,
%   CFO, offset and noise do not depend on any receiver setting, so all
%   alternatives of a decision see identical samples. An optional spec.h (tap
%   column) replaces the named channel profile.

d = struct('mbps',12,'octets',100,'channel','flat','snrDb',20,'cfoMaxHz',200e3, ...
    'cfoHz',[],'nBefore',[50 300],'nAfter',100);
for f = fieldnames(d).'
    if ~isfield(spec,f{1}), spec.(f{1}) = d.(f{1}); end
end
s = RandStream('mrg32k3a','Seed',seed);
s.Substream = n;
psdu = double(rand(s,8*spec.octets,1) > 0.5);
scr = bitget(randi(s,127),1:7);
cfo = spec.cfoMaxHz*(2*rand(s)-1);
if ~isempty(spec.cfoHz), cfo = spec.cfoHz; end
nBefore = randi(s,[spec.nBefore(1) spec.nBefore(end)]);
[x,info] = tx_packet(psdu,spec.mbps,scr);
p = ofdm_params();
if isfield(spec,'h'), h = spec.h; else, h = channel_profiles(spec.channel); end
[y,truth] = run_channel(x,struct('h',h, ...
    'nBefore',nBefore,'nAfter',spec.nAfter,'cfoHz',cfo,'snrDb',spec.snrDb, ...
    'fs',p.fs,'stream',s));
end
