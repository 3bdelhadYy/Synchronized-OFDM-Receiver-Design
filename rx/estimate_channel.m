function [H, noiseVar, ok] = estimate_channel(x, ltf1Start, backoff, p)
%ESTIMATE_CHANNEL Estimate the channel from the two LTF symbols.
% Inputs: x (received samples), ltf1Start (first LTF start), backoff, p.
% Outputs: H (64x1), noiseVar (single FFT-output variance), ok.
H = zeros(p.Nfft,1);
noiseVar = 0;
x = x(:);
ok = isscalar(ltf1Start) && isscalar(backoff) && ltf1Start == fix(ltf1Start) && ...
     backoff == fix(backoff) && ltf1Start >= 1 && backoff >= 0;
if ~ok
    return;
end
start1 = ltf1Start-backoff;
start2 = start1+p.Nfft;
if start1 < 1 || start2+p.Nfft-1 > numel(x)
    ok = false;
    return;
end
Y1 = fft(x(start1:start1+p.Nfft-1));
Y2 = fft(x(start2:start2+p.Nfft-1));
active = p.activeBins;
H(active) = ((Y1(active)+Y2(active))/2)./p.ltfFreq(active);
noiseVar = mean(abs(Y1(active)-Y2(active)).^2/2);
ok = isfinite(noiseVar) && isreal(noiseVar) && noiseVar >= 0;
if ~ok
    noiseVar = 0;
end
end
