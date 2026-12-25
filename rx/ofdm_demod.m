function [Y, ok] = ofdm_demod(x, firstSymStart, nSym, backoff, p)
%OFDM_DEMOD Extract and FFT 802.11a OFDM symbols.
% Inputs: x (received samples), firstSymStart (first CP sample), nSym,
% backoff, p (OFDM parameters). Outputs: Y (64xnSym), ok (valid).
x = x(:);
ok = isscalar(firstSymStart) && isscalar(nSym) && isscalar(backoff) && ...
     firstSymStart == fix(firstSymStart) && nSym == fix(nSym) && backoff == fix(backoff) && ...
     nSym >= 0 && backoff >= 0;
if ~ok
    Y = zeros(p.Nfft,0);
    return;
end
Y = zeros(p.Nfft,nSym);
for n = 0:nSym-1
    start = firstSymStart + p.Nsym*n + p.Ncp - backoff;
    if start < 1 || start+p.Nfft-1 > numel(x)
        ok = false;
        Y = zeros(p.Nfft,nSym);
        return;
    end
    Y(:,n+1) = fft(x(start:start+p.Nfft-1));
end
end
