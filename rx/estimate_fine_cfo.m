function [dfHz, Pltf] = estimate_fine_cfo(x, ltf1Start, p)
%ESTIMATE_FINE_CFO Estimate residual CFO from two consecutive LTF symbols.
%   [dfHz,Pltf] = estimate_fine_cfo(x,ltf1Start,p)
%   ltf1Start is the 1-based index of the first LTF symbol.

x = x(:);
ltf1Start = round(ltf1Start);
if isempty(x) || ~isfinite(ltf1Start) || ltf1Start < 1 || ...
        ltf1Start+2*p.Nfft-1 > numel(x)
    dfHz = NaN;
    Pltf = 0;
    return;
end
n = (0:p.Nfft-1).';
firstIndex = ltf1Start+n;
secondIndex = ltf1Start+p.Nfft+n;
Pltf = sum(x(secondIndex).*conj(x(firstIndex)));
if abs(Pltf) == 0 || ~isfinite(real(Pltf)) || ~isfinite(imag(Pltf))
    dfHz = NaN;
    return;
end
% The 64-sample lag phase estimates only the residual CFO.
dfHz = p.fs/(2*pi*p.Nfft)*angle(Pltf);
end
