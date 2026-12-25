function q = ref_ltf_rho(y,dList,p,fx)
%REF_LTF_RHO fi reference of fx_ltf_rho: one correlator pass per start sample.
%   q = ref_ltf_rho(y,dList,p,fx), y: stored integers. Slow.

R = fx.refBits;
yBits = fx.inputBits+1+fx.ncoGuardBits;
t = ifft(p.ltfFreq(:));
refRe = reinterpretcast(ref_cast(real(t),R,R+1,'Nearest'),numerictype(1,R,0));
refIm = reinterpretcast(ref_cast(imag(t),R,R+1,'Nearest'),numerictype(1,R,0));
eRef = ref_int(fi(sum(refRe.*refRe+refIm.*refIm),1,54,0));

yr = fi(real(y(:)),1,yBits,0);
yi = fi(imag(y(:)),1,yBits,0);
corrRe = fi(0,1,yBits+R+1+6,0);
corrIm = corrRe;
energy = fi(0,1,2*yBits+1+6,0);
q = zeros(numel(dList),1);
for k = 1:numel(dList)
    idx = dList(k)+(0:63).';
    corrRe(:) = sum(yr(idx).*refRe+yi(idx).*refIm);
    corrIm(:) = sum(yi(idx).*refRe-yr(idx).*refIm);
    energy(:) = sum(yr(idx).*yr(idx)+yi(idx).*yi(idx));
    len = 0;
    while bitsra(energy,len) > 0
        len = len+1;
    end
    shift = max(ceil((len-fx.energyBits)/2),0);
    cr = ref_int(bitsra(corrRe,shift));
    ci = ref_int(bitsra(corrIm,shift));
    ex = ref_int(bitsra(energy,2*shift));
    q(k) = ref_divide(cr^2+ci^2,eRef*ex,fx.rhoBits);
end
end
