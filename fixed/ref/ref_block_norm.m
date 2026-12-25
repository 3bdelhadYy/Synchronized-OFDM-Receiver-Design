function [P,E1,E2] = ref_block_norm(P,E1,E2,bits)
%REF_BLOCK_NORM fi reference of fx_block_norm (leading-one detector + shifter).
%   [P,E1,E2] = ref_block_norm(P,E1,E2,bits), stored integers in and out.

re = fi(real(P),1,54,0);
im = fi(imag(P),1,54,0);
a = fi(E1,1,54,0);
b = fi(E2,1,54,0);
outRe = zeros(size(E1));
outIm = outRe; outA = outRe; outB = outRe;
for k = 1:numel(E1)
    largest = a(k);
    if b(k) > largest
        largest = b(k);
    end
    len = 0;
    while bitsra(largest,len) > 0
        len = len+1;
    end
    shift = max(len-(bits-1),0);
    outRe(k) = ref_int(bitsra(re(k),shift));
    outIm(k) = ref_int(bitsra(im(k),shift));
    outA(k) = ref_int(bitsra(a(k),shift));
    outB(k) = ref_int(bitsra(b(k),shift));
end
P = complex(outRe,outIm);
E1 = outA;
E2 = outB;
end
