function [P,E1,E2,nUsed,nSat] = fx_cp_sums(y,d,nSym,p,fx)
%FX_CP_SUMS CP correlation and energies added over several OFDM symbols.
%   [P,E1,E2,nUsed,nSat] = fx_cp_sums(y,d,nSym,p,fx)
%   y: corrected samples (complex integers), d: first CP sample of symbol 1.
%   Symbols that do not fit in y are skipped; nUsed counts the others.

yBits = fx.inputBits+1+fx.ncoGuardBits;
P = 0; E1 = 0; E2 = 0; nUsed = 0; nSat = 0;
% One symbol sum has 16 terms; nSym of them need log2(nSym) more bits.
accBits = 2*yBits+1+ceil(log2(p.Ncp))+ceil(log2(nSym));
for m = 0:nSym-1
    start = d+p.Nsym*m;
    last = start+p.Ncp+p.Nfft-1;
    if start >= 1 && last <= numel(y)
        [Pm,E1m,E2m,satP,satE] = fx_lag_corr(y(start:last),p.Ncp,p.Nfft,yBits);
        [P,satAccP] = fx_saturate(P+Pm,accBits);
        [E1,satAccE1] = fx_saturate(E1+E1m,accBits);
        [E2,satAccE2] = fx_saturate(E2+E2m,accBits);
        nSat = nSat+satP+satE+satAccP+satAccE1+satAccE2;
        nUsed = nUsed+1;
    end
end
end
