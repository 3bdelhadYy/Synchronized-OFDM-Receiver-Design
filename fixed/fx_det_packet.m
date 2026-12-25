function [det,plateauSum,nSat] = fx_det_packet(xq,cfg,fx)
%FX_DET_PACKET Fixed-point version of detect_packet.
%   [det,plateauSum,nSat] = fx_det_packet(xq,cfg,fx)
%   xq: quantized input. det has the fields of detect_packet, with det.P and
%   det.M in integer units. plateauSum: integer sum of P over the middle half
%   of the run (input of the coarse CFO CORDIC). nSat: struct of counts.

det = struct('found',false,'plateauStart',[],'plateauEnd',[], ...
    'cfoIdx',[],'P',[],'M',[]);
plateauSum = 0;
nSat = struct('stfCorr',0,'stfEnergy',0,'cfoSum',0);
[P,E1,E2,nSat.stfCorr,nSat.stfEnergy] = fx_lag_corr(xq,cfg.stfL,16,fx.inputBits);
if isempty(P)
    return;
end
det.P = P;
% M is only for plots; no decision uses it.
det.M = zeros(numel(P),1);
ok = E1 > 0 & E2 > 0;
det.M(ok) = min(abs(P(ok)).^2./(E1(ok).*E2(ok)),1);

above = fx_detect(P,E1,E2,cfg.stfThreshold,fx,fx.detMinPower*cfg.stfL);
edges = diff([0; above; 0]);
starts = find(edges == 1);
stops = find(edges == -1)-1;
i = find(stops-starts+1 >= cfg.stfMinRun,1);
if isempty(i)
    return;
end
det.found = true;
det.plateauStart = starts(i);
det.plateauEnd = stops(i);
% Middle half of the run, as in detect_packet: the edges are contaminated.
radius = floor((stops(i)-starts(i))/4);
det.cfoIdx = (starts(i)+radius:stops(i)-radius).';

% The accumulator is sized for 2^cfoSumLog2 terms, so it stops counting there.
% A real STF plateau is far shorter.
used = det.cfoIdx(1:min(end,2^fx.cfoSumLog2));
accBits = 2*fx.inputBits+1+ceil(log2(cfg.stfL))+fx.cfoSumLog2;
[plateauSum,nSat.cfoSum] = fx_saturate(sum(P(used)),accBits);
end
