function s = cp_timing(x, nominalStart, nSym, cfg, p)
%CP_TIMING Search CP offsets around a nominal OFDM symbol start.
%   s = cp_timing(x,nominalStart,nSym,cfg,p)
%   nominalStart is the expected first CP sample of the first symbol.

s = struct('offset',0,'offsets',[],'metric',[],'symStart',1, ...
    'nUsed',0,'valid',false);
x = x(:);
nx = numel(x);
s.offsets = (-cfg.cpSearch:cfg.cpSearch).';
s.metric = zeros(numel(s.offsets),1);
if nx == 0 || nominalStart < 1 || nSym < 1
    s.symStart = nominalStart;
    return;
end

% One lag-64 product and 16-sample moving sums avoid repeated symbol work.
productValue = x(p.Nfft+1:nx).*conj(x(1:nx-p.Nfft));
productSum = cumsum([0;productValue]);
powerValue = abs(x).^2;
powerSum = cumsum([0;powerValue]);
e1All = powerSum(p.Ncp+1:p.Ncp+nx-p.Ncp+1)-powerSum(1:nx-p.Ncp+1);
latePowerValue = abs(x(p.Nfft+1:nx)).^2;
latePowerSum = cumsum([0;latePowerValue]);
e2All = latePowerSum(p.Ncp+1:p.Ncp+nx-p.Nfft-p.Ncp+1)- ...
    latePowerSum(1:nx-p.Nfft-p.Ncp+1);

for offsetIndex = 1:numel(s.offsets)
    pSum = 0;
    e1Sum = 0;
    e2Sum = 0;
    nUsed = 0;
    for symbolIndex = 0:nSym-1
        d = nominalStart+s.offsets(offsetIndex)+p.Nsym*symbolIndex;
        if d >= 1 && d+p.Ncp-1+p.Nfft <= nx
            pSum = pSum+(productSum(d+p.Ncp)-productSum(d));
            e1Sum = e1Sum+e1All(d);
            e2Sum = e2Sum+e2All(d);
            nUsed = nUsed+1;
        end
    end
    if nUsed > 0 && e1Sum > 0 && e2Sum > 0
        metricValue = abs(pSum)/sqrt(e1Sum*e2Sum);
        s.metric(offsetIndex) = min(max(real(metricValue),0),1);
    end
end

[~, maxIndex] = max(s.metric);
s.offset = s.offsets(maxIndex);
s.symStart = nominalStart+s.offset;
s.nUsed = 0;
for symbolIndex = 0:nSym-1
    d = s.symStart+p.Nsym*symbolIndex;
    if d >= 1 && d+p.Ncp-1+p.Nfft <= nx
        s.nUsed = s.nUsed+1;
    end
end
s.valid = s.nUsed>0;
if ~s.valid
    s.offset = 0;
    s.symStart = nominalStart;
end
end
