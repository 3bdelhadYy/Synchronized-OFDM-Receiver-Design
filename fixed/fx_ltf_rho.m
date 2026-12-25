function [q,nSatCorr,nSatEnergy] = fx_ltf_rho(y,dList,p,fx)
%FX_LTF_RHO Normalized LTF correlation at consecutive start samples (integers).
%   [q,nSatCorr,nSatEnergy] = fx_ltf_rho(y,dList,p,fx)
%   y: corrected samples (complex integers). dList: consecutive starts d with
%   d+63 <= numel(y). q = rho*2^rhoBits, rho = |c|^2/(Eref*Ex).

ref = fx_ltf_reference(p,fx);
eRef = sum(real(ref).^2+imag(ref).^2);
L = numel(ref);
yBits = fx.inputBits+1+fx.ncoGuardBits;

segment = y(dList(1):dList(end)+L-1);
% Matched filter = sum of x[d+n] conj(ref[n]); all terms are integers.
c = conv(segment,conj(ref(end:-1:1)));
c = c(L:numel(segment));
[c,nSatCorr] = fx_saturate(c,yBits+fx.refBits+1+ceil(log2(L)));
total = [0; cumsum(real(segment).^2+imag(segment).^2)];
assert(total(end) < 2^53,'fixed:notExact','Energy sum is not exact.');
[energy,nSatEnergy] = fx_saturate(total(L+1:end)-total(1:end-L),2*yBits+1+ceil(log2(L)));

% Block normalization: c loses "shift" bits, the energy 2*shift, rho is unchanged.
[~,len] = log2(energy);
shift = max(ceil((len-fx.energyBits)/2),0);
q = fx_ratio(floor(c./2.^shift),eRef,floor(energy./4.^shift),fx);
end
