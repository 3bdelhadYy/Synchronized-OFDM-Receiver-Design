function [t,nSatCorr,nSatEnergy] = fx_ltf_timing(y,searchRange,cfg,p,fx)
%FX_LTF_TIMING Fixed-point version of ltf_timing with the same decision rules.
%   [t,nSatCorr,nSatEnergy] = fx_ltf_timing(y,searchRange,cfg,p,fx)
%   y: corrected samples (complex integers). t has the fields of ltf_timing;
%   t.rho is the quantized metric converted to double.

t = struct('found',false,'ltf1Start',[],'ltf2Start',[], ...
    'secondPeakOffset',[],'d',[],'rho',[]);
nSatCorr = 0;
nSatEnergy = 0;
method = lower(cfg.ltfMethod);
if ~any(strcmp(method,{'single','pair','firstpath'}))
    error('ofdm:badMethod','Unknown LTF timing method.');
end
L = p.Nfft;
lastValid = numel(y)-L+1;
first = max(1,floor(searchRange(1)));
last = min(lastValid,floor(searchRange(2)));
if last < first
    return;
end

% The pair sum and the second peak look 64 (+15) samples past the range.
dExt = (first:min(lastValid,last+L+15)).';
[q,nSatCorr,nSatEnergy] = fx_ltf_rho(y,dExt,p,fx);
d = (first:last).';
pairSum = q(1:numel(d));
hasSecond = (1:numel(d)).'+L <= numel(q);
pairSum(hasSecond) = pairSum(hasSecond)+q(find(hasSecond)+L);

k = choose_start(q(1:numel(d)),pairSum,method,cfg.ltfPathRatio,fx);
d0 = d(k);
t.d = d;
t.rho = q(1:numel(d))/2^fx.rhoBits;
t.ltf1Start = d0;
t.ltf2Start = d0+L;
t.secondPeakOffset = second_peak(q,dExt,d0,L,lastValid);
% Mean of the two metrics >= threshold, written without the division by 2.
t.found = pairSum(k) >= fx_nearest(2*cfg.ltfThreshold*2^fx.rhoBits);
end

function k = choose_start(q,pairSum,method,pathRatio,fx)
% Index of the chosen start; max returns the first maximum, as in ltf_timing.
if strcmp(method,'single')
    [~,k] = max(q);
    return;
end
[peak,k] = max(pairSum);
if strcmp(method,'firstpath')
    % Earliest sample within 15 before the peak that reaches ratio*peak.
    window = (max(1,k-15):k).';
    ratio = fx_nearest(pathRatio*2^fx.ratioBits);
    hit = find(pairSum(window)*2^fx.ratioBits >= ratio*peak,1);
    if ~isempty(hit)
        k = window(hit);
    end
end
end

function offset = second_peak(q,dExt,d0,L,lastValid)
% Largest metric within 15 samples of d0+64, relative to d0.
offset = [];
near = find(dExt >= d0+L-15 & dExt <= d0+L+15);
if ~isempty(near) && d0+L <= lastValid
    [~,i] = max(q(near));
    offset = dExt(near(i))-d0;
end
end
