function [y,nSat] = fx_nco_rotate(x,word,fx)
%FX_NCO_ROTATE Multiply samples by exp(-j*2*pi*word*n/2^ncoPhaseBits).
%   [y,nSat] = fx_nco_rotate(x,word,fx)
%   x: complex integers sB.(B-1). y: complex integers s(B+1+g).(B-1+g).
%   The phase is zero at the first sample of x, as in correct_cfo.

[cosTable,sinTable] = fx_nco_table(fx);
n = (0:numel(x)-1).';
assert(numel(x)*abs(word) < 2^53,'fixed:notExact','NCO phase is not exact.');
% Phase accumulator: n*word modulo one turn equals repeated wrapping addition.
phase = mod(n*word,2^fx.ncoPhaseBits);
address = floor(phase*2^(fx.ncoTableBits-fx.ncoPhaseBits));
c = cosTable(address+1);
s = sinTable(address+1);

% (a+jb)(c-js): four products and two additions, kept at full precision.
re = real(x).*c+imag(x).*s;
im = imag(x).*c-real(x).*s;
% Drop from A-2 extra fraction bits to the g guard bits, rounding once.
divisor = 2^(fx.ncoAmpBits-2-fx.ncoGuardBits);
[y,nSat] = fx_saturate(fx_nearest(complex(re,im)/divisor), ...
    fx.inputBits+1+fx.ncoGuardBits);
end
