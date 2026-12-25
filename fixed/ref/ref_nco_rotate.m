function [y,nSat] = ref_nco_rotate(x,word,fx)
%REF_NCO_ROTATE fi reference of fx_nco_rotate (accumulator, table, multiplier).
%   [y,nSat] = ref_nco_rotate(x,word,fx), stored integers in and out. Slow.

B = fx.inputBits;
N = fx.ncoPhaseBits;
T = fx.ncoTableBits;
A = fx.ncoAmpBits;
n = numel(x);

angle = 2*pi*(0:2^T-1).'/2^T;
cosRom = ref_cast(cos(angle),A,A-2,'Nearest');
sinRom = ref_cast(sin(angle),A,A-2,'Nearest');

% Unsigned phase accumulator that wraps once per turn.
acc = fi(0,0,N,0,fimath('OverflowAction','Wrap'));
step = fi(mod(word,2^N),0,N,0);
address = zeros(n,1);
for k = 1:n
    phase = double(storedInteger(acc));
    address(k) = floor(phase*2^(T-N));
    acc(:) = acc+step;
end
c = cosRom(address+1);
s = sinRom(address+1);

xr = fi(real(x(:)),1,B,0);
xi = fi(imag(x(:)),1,B,0);
xr = reinterpretcast(xr,numerictype(1,B,B-1));
xi = reinterpretcast(xi,numerictype(1,B,B-1));
W = B+1+fx.ncoGuardBits;
F = B-1+fx.ncoGuardBits;
[re,nRe] = ref_cast(xr.*c+xi.*s,W,F,'Nearest');
[im,nIm] = ref_cast(xi.*c-xr.*s,W,F,'Nearest');
y = complex(ref_int(re),ref_int(im));
nSat = nRe+nIm;
end
