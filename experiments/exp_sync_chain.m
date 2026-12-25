function res = exp_sync_chain(x, cfg, p)
%EXP_SYNC_CHAIN The synchronization steps of rx/receiver.m without decoding.
%   res = exp_sync_chain(x,cfg,p). Fields as receiver; res.yFine is [] if a
%   stage failed. demod_decode(res,cfg,p) finishes the packet, so several
%   back-end settings can share one synchronization. Every script that uses it
%   checks it against receiver() (exp_check_chain).

x = x(:);
res = struct('ok',false,'status','no_packet','det',[],'cfoCoarse',[], ...
    'cfoFine',[],'cfoTotal',[],'yCoarse',[],'yFine',[],'ltf',[],'cp',[]);
res.det = detect_packet(x,cfg,p);
if ~res.det.found, return; end
res.cfoCoarse = estimate_coarse_cfo(res.det.P,res.det.cfoIdx,p);
res.yCoarse = correct_cfo(x,res.cfoCoarse,p.fs);
res.ltf = ltf_timing(res.yCoarse,[res.det.plateauStart+64, res.det.plateauEnd+192],cfg,p);
res.status = 'no_ltf';
if ~res.ltf.found, return; end
cfoFine = estimate_fine_cfo(res.yCoarse,res.ltf.ltf1Start,p);
if isnan(cfoFine), return; end
res.cfoFine = cfoFine;
res.cfoTotal = res.cfoCoarse+cfoFine;
res.yFine = correct_cfo(res.yCoarse,cfoFine,p.fs);
end
