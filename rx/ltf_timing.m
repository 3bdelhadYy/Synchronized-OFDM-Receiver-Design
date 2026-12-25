function t = ltf_timing(x, searchRange, cfg, p)
%LTF_TIMING Locate the first LTF symbol and evaluate paired LTF correlation.
%   t = ltf_timing(x,searchRange,cfg,p)
%   searchRange is [first last], cfg is rx_config(), and p is ofdm_params().

t = struct('found',false,'ltf1Start',[],'ltf2Start',[], ...
    'secondPeakOffset',[],'d',[],'rho',[]);
x = x(:);
nx = numel(x);
if nx < p.Nfft
    return;
end

method = lower(cfg.ltfMethod);
if ~any(strcmp(method,{'single','pair','firstpath'}))
    error('ofdm:badMethod','Unknown LTF timing method.');
end

firstCandidate = max(1,floor(searchRange(1)));
lastCandidate = min(nx-p.Nfft+1,floor(searchRange(2)));
if lastCandidate < firstCandidate
    return;
end

ref = ifft(p.ltfFreq,p.Nfft);
ref = ref(:);
refEnergy = sum(abs(ref).^2);

% A 64-sample correlation plus the pair and first-path lookahead are computed once.
extendedLast = min(nx-p.Nfft+1,lastCandidate+p.Nfft+15);
dExtended = (firstCandidate:extendedLast).';
kernel = conj(ref(end:-1:1));
correlation = conv(x,kernel);
correlation = correlation(p.Nfft:p.Nfft+nx-p.Nfft);

powerSum = cumsum([0;abs(x).^2]);
energies = powerSum(p.Nfft+1:p.Nfft+nx-p.Nfft+1)-powerSum(1:nx-p.Nfft+1);
maximumEnergy = max(energies);

rhoExtended = zeros(numel(dExtended),1);
for i = 1:numel(dExtended)
    dValue = dExtended(i);
    energy = energies(dValue);
    if dValue+p.Nfft-1 <= nx && refEnergy > 0 && ...
            energy >= 1e-10*maximumEnergy && energy > 0
        rhoExtended(i) = abs(correlation(dValue))^2/(refEnergy*energy);
    end
end
rhoExtended = min(max(real(rhoExtended),0),1);

d = (firstCandidate:lastCandidate).';
t.d = d;
t.rho = rhoExtended(1:numel(d));

pairSum = zeros(numel(d),1);
for i = 1:numel(d)
    dValue = d(i);
    rhoFirst = t.rho(i);
    secondIndex = dValue+p.Nfft-firstCandidate+1;
    rhoSecond = 0;
    if dValue+p.Nfft+p.Nfft-1 <= nx && ...
            secondIndex <= numel(rhoExtended)
        rhoSecond = rhoExtended(secondIndex);
    end
    pairSum(i) = rhoFirst+rhoSecond;
end

switch method
    case 'single'
        [~, maxIndex] = max(t.rho);
        d0 = d(maxIndex);
    case 'pair'
        [~, maxIndex] = max(pairSum);
        d0 = d(maxIndex);
    otherwise
        [~, maxIndex] = max(pairSum);
        d0 = d(maxIndex);
        d0Pair = pairSum(maxIndex);
        lowerBound = max(d(1),d0-15);
        upperBound = min(d(end),d0);
        candidateIndices = find(d >= lowerBound & d <= upperBound);
        selectedIndex = candidateIndices(end);
        for i = 1:numel(candidateIndices)
            candidateIndex = candidateIndices(i);
            % Earliest candidate on the rising edge identifies the first path.
            if pairSum(candidateIndex) >= cfg.ltfPathRatio*d0Pair
                selectedIndex = candidateIndex;
                break;
            end
        end
        d0 = d(selectedIndex);
end

t.ltf1Start = d0;
t.ltf2Start = d0+p.Nfft;

secondCenter = d0+p.Nfft;
secondFirst = max(dExtended(1),secondCenter-15);
secondLast = min(dExtended(end),secondCenter+15);
if secondLast >= secondFirst && secondCenter+p.Nfft-1 <= nx
    secondIndices = find(dExtended >= secondFirst & dExtended <= secondLast);
    [~, localIndex] = max(rhoExtended(secondIndices));
    secondPeak = dExtended(secondIndices(localIndex));
    t.secondPeakOffset = secondPeak-d0;
else
    t.secondPeakOffset = [];
end

pairIndex = d0-firstCandidate+1;
rhoMean = pairSum(pairIndex)/2;
t.found = isfinite(rhoMean) && rhoMean >= cfg.ltfThreshold;
end
