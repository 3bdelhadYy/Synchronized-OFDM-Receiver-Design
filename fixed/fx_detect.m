function above = fx_detect(P,E1,E2,threshold,fx,minEnergy)
%FX_DETECT Test |P|^2 >= threshold*E1*E2 in integers, without division.
%   above = fx_detect(P,E1,E2,threshold,fx,minEnergy), P/E1/E2 from fx_lag_corr.
%   minEnergy (default 0): both window energies must reach it (LSB^2).

if nargin < 6
    minEnergy = 0;
end
% Compared on the full accumulator values, before the block shift.
strong = E1 >= minEnergy & E2 >= minEnergy;

[P,E1,E2] = fx_block_norm(P,E1,E2,fx.detBits);
thr = fx_nearest(threshold*2^fx.thrBits);
left = (real(P).^2+imag(P).^2)*2^fx.thrBits;
right = thr*(E1.*E2);
assert(all(left < 2^53) && all(right < 2^53),'fixed:notExact','Compare is not exact.');
% A window that is empty after the shift carries no packet (zero-energy guard).
above = strong & E1 > 0 & E2 > 0 & left >= right;
end
