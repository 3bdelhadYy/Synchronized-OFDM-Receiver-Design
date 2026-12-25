function det = detect_packet(x, cfg, ~)
%DETECT_PACKET Detect the first sufficiently long STF correlation plateau.
%   det = detect_packet(x,cfg,p)
%   x is the received signal, cfg is rx_config(), and p is ofdm_params().

det = struct('found',false,'plateauStart',[],'plateauEnd',[], ...
    'cfoIdx',[],'P',[],'M',[]);
x = x(:);
if isempty(x)
    return;
end

[P, M] = stf_metric(x,cfg.stfL,16);
det.P = P;
det.M = M;
if isempty(M)
    return;
end

above = M(:).' >= cfg.stfThreshold;
runs = diff([0,above,0]);
runStarts = find(runs == 1);
runEnds = find(runs == -1)-1;
for i = 1:numel(runStarts)
    runLength = runEnds(i)-runStarts(i)+1;
    if runLength >= cfg.stfMinRun
        det.found = true;
        det.plateauStart = runStarts(i);
        det.plateauEnd = runEnds(i);

        % Use the middle half because plateau edges are contaminated by channel/transitions.
        middleRadius = floor((runLength-1)/4);
        middleStart = runStarts(i)+middleRadius;
        middleEnd = runEnds(i)-middleRadius;
        det.cfoIdx = (middleStart:middleEnd).';
        break;
    end
end
end
