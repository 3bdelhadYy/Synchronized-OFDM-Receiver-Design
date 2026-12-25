function [v,nSat] = fx_saturate(v,wordBits)
%FX_SATURATE Clip integers to a signed word and count the clipped values.
%   [v,nSat] = fx_saturate(v,wordBits), v real or complex integers.
%   Real and imaginary parts are counted separately.

% Doubles hold integers exactly only up to 2^53.
assert(wordBits <= 53,'fixed:wordTooWide','Word of %d bits is not exact in double.',wordBits);
if isreal(v)
    low = -2^(wordBits-1);
    high = 2^(wordBits-1)-1;
    nSat = nnz(v > high | v < low);
    v = min(max(v,low),high);
else
    [re,nRe] = fx_saturate(real(v),wordBits);
    [im,nIm] = fx_saturate(imag(v),wordBits);
    v = complex(re,im);
    nSat = nRe+nIm;
end
end
