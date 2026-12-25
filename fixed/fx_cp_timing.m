function [s,nSat] = fx_cp_timing(y,nominalStart,nSym,cfg,p,fx)
%FX_CP_TIMING Fixed-point version of cp_timing with the same decision rules.
%   [s,nSat] = fx_cp_timing(y,nominalStart,nSym,cfg,p,fx)
%   y: corrected samples (complex integers). s has the fields of cp_timing.
%   The offset is chosen on the squared metric |P|^2/(E1*E2): same maximum,
%   no square root.

s = struct('offset',0,'offsets',(-cfg.cpSearch:cfg.cpSearch).','metric',[], ...
    'symStart',nominalStart,'nUsed',0,'valid',false);
q = zeros(numel(s.offsets),1);
s.metric = q;
nSat = 0;
if isempty(y) || nominalStart < 1 || nSym < 1
    return;
end
for k = 1:numel(s.offsets)
    [P,E1,E2,~,sat] = fx_cp_sums(y,nominalStart+s.offsets(k),nSym,p,fx);
    nSat = nSat+sat;
    [P,E1,E2] = fx_block_norm(P,E1,E2,fx.detBits);
    q(k) = fx_ratio(P,E1,E2,fx);
end
[~,best] = max(q);
% sqrt is only for display, to match the scale of cp_timing.
s.metric = sqrt(q/2^fx.rhoBits);
s.offset = s.offsets(best);
s.symStart = nominalStart+s.offset;
[~,~,~,s.nUsed] = fx_cp_sums(y,s.symStart,nSym,p,fx);
s.valid = s.nUsed > 0;
if ~s.valid
    s.offset = 0;
    s.symStart = nominalStart;
end
end
