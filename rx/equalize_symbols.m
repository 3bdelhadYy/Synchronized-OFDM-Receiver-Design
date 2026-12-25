function [X, g, v] = equalize_symbols(Y, H, noiseVar, method, p)
%EQUALIZE_SYMBOLS Equalize OFDM symbols with ZF or MMSE.
% Inputs: Y (64xN), H (64x1), noiseVar, method, p.
% Outputs: X (64xN), g (64x1), v (64x1).
Y = Y(:,:);
if size(Y,1) ~= p.Nfft || numel(H) ~= p.Nfft
    error('ofdm:badEqualize','Y and H must use the 64 OFDM bins.');
end
if ~isnumeric(noiseVar) || ~isscalar(noiseVar)
    error('ofdm:badNoiseVar','noiseVar must be numeric.');
end
noiseVar = real(noiseVar);
if noiseVar < 0
    error('ofdm:badNoiseVar','noiseVar cannot be negative.');
end
method = lower(method);
if ~any(strcmp(method,{'zf','mmse'}))
    error('ofdm:badEqualizer','method must be ''zf'' or ''mmse''.');
end

H = H(:);
h2 = abs(H).^2;
g = ones(p.Nfft,1);
v = zeros(p.Nfft,1);
X = zeros(p.Nfft,size(Y,2));
zeroBin = (abs(H) == 0);
if strcmp(method,'zf')
    nonzero = ~zeroBin;
    X(nonzero,:) = Y(nonzero,:)./H(nonzero);
    v(nonzero) = noiseVar./h2(nonzero);
else
    den = h2+noiseVar;
    nonzero = ~zeroBin & den > 0;
    g(nonzero) = h2(nonzero)./den(nonzero);
    v(nonzero) = g(nonzero).*(1-g(nonzero));
    X(nonzero,:) = Y(nonzero,:).*conj(H(nonzero))./den(nonzero);
end
X(zeroBin,:) = 0;
g(zeroBin) = 1;
v(zeroBin) = Inf;
X(~isfinite(real(X)) | ~isfinite(imag(X))) = 0;
end
