function [P,E1,E2,q] = ref_cp_metric(y,d,nSym,p,fx)
%REF_CP_METRIC fi reference of fx_cp_sums, block normalization and fx_ratio.
%   [P,E1,E2,q] = ref_cp_metric(y,d,nSym,p,fx), y: stored integers.
%   P, E1, E2 are the sums before normalization, q the quantized metric.

yBits = fx.inputBits+1+fx.ncoGuardBits;
accBits = 2*yBits+1+ceil(log2(p.Ncp))+ceil(log2(nSym));
accRe = fi(0,1,accBits,0);
accIm = accRe; acc1 = accRe; acc2 = accRe;
for m = 0:nSym-1
    start = d+p.Nsym*m;
    last = start+p.Ncp+p.Nfft-1;
    if start >= 1 && last <= numel(y)
        [Pm,E1m,E2m] = ref_lag_corr(y(start:last),p.Ncp,p.Nfft,yBits);
        accRe(:) = accRe+fi(real(Pm),1,accBits,0);
        accIm(:) = accIm+fi(imag(Pm),1,accBits,0);
        acc1(:) = acc1+fi(E1m,1,accBits,0);
        acc2(:) = acc2+fi(E2m,1,accBits,0);
    end
end
P = complex(ref_int(accRe),ref_int(accIm));
E1 = ref_int(acc1);
E2 = ref_int(acc2);
[Pn,a,b] = ref_block_norm(P,E1,E2,fx.detBits);
q = ref_divide(real(Pn)^2+imag(Pn)^2,a*b,fx.rhoBits);
end
