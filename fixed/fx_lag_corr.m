function [P,E1,E2,nSatP,nSatE] = fx_lag_corr(x,L,N,xBits)
%FX_LAG_CORR Delayed autocorrelation and the two window energies (integers).
%   [P,E1,E2,nSatP,nSatE] = fx_lag_corr(x,L,N,xBits)
%   x: complex integers of xBits per part. L: window length, N: lag.
%   P(d) = sum x[d+n+N] conj(x[d+n]), E1/E2 = energy of the early/late window,
%   n = 0..L-1. Used for the STF (L, 16), the LTF (64, 64) and the CP (16, 64).

% One product needs 2*xBits+1 bits (two full-scale terms), the sum log2(L) more.
accBits = 2*xBits+1+ceil(log2(L));
count = max(numel(x)-L-N+1,0);
if count == 0
    P = zeros(0,1); E1 = zeros(0,1); E2 = zeros(0,1); nSatP = 0; nSatE = 0;
    return;
end
late = x(1+N:end);
early = x(1:end-N);
[P,nSatP] = fx_saturate(window_sum(late.*conj(early),L,count),accBits);
power = real(x).^2+imag(x).^2;
[E1,nSatE1] = fx_saturate(window_sum(power,L,count),accBits);
[E2,nSatE2] = fx_saturate(window_sum(power(1+N:end),L,count),accBits);
nSatE = nSatE1+nSatE2;
end

function s = window_sum(v,L,count)
% Difference of running totals: same integers as "add new, subtract old".
total = [0; cumsum(v)];
assert(max(abs(total)) < 2^53,'fixed:notExact','Running sum is not exact in double.');
s = total(L+1:L+count)-total(1:count);
end
