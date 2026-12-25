function [P,E1,E2] = ref_lag_corr(x,L,N,xBits)
%REF_LAG_CORR fi reference of fx_lag_corr: recursive moving sums.
%   [P,E1,E2] = ref_lag_corr(x,L,N,xBits)
%   x: stored integers of the samples. Outputs: stored integers as double.
%   The accumulators are updated as hardware would: drop the oldest product,
%   add the newest one.

accBits = 2*xBits+1+ceil(log2(L));
count = numel(x)-L-N+1;
xr = fi(real(x(:)),1,xBits,0);
xi = fi(imag(x(:)),1,xBits,0);
late = 1+N:numel(x);
early = 1:numel(x)-N;
% later sample times conjugate of the earlier one
pr = xr(late).*xr(early)+xi(late).*xi(early);
pim = xi(late).*xr(early)-xr(late).*xi(early);
power = xr.*xr+xi.*xi;

sumRe = running_sum(pr,L,count,accBits);
sumIm = running_sum(pim,L,count,accBits);
P = complex(sumRe,sumIm);
E1 = running_sum(power,L,count,accBits);
E2 = running_sum(power(late),L,count,accBits);
end

function s = running_sum(v,L,count,accBits)
acc = fi(0,1,accBits,0);
for n = 1:L
    acc(:) = acc+v(n);
end
out = fi(zeros(count,1),1,accBits,0);
out(1) = acc;
for d = 2:count
    acc(:) = acc-v(d-1);
    acc(:) = acc+v(d+L-1);
    out(d) = acc;
end
s = ref_int(out);
end
