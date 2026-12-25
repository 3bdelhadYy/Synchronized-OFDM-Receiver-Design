function above = ref_detect(P,E1,E2,threshold,fx,minEnergy)
%REF_DETECT fi reference of fx_detect: |P|^2 >= threshold*E1*E2.
%   above = ref_detect(P,E1,E2,threshold,fx,minEnergy), stored integers in.

if nargin < 6
    minEnergy = 0;
end
% Floor comparator on the full accumulator words.
limit = fi(minEnergy,1,54,0);
strong = fi(E1,1,54,0) >= limit & fi(E2,1,54,0) >= limit;

[P,E1,E2] = ref_block_norm(P,E1,E2,fx.detBits);
D = fx.detBits;
re = fi(real(P),1,D,0);
im = fi(imag(P),1,D,0);
a = fi(E1,1,D,0);
b = fi(E2,1,D,0);
thr = ref_cast(threshold,fx.thrBits+2,fx.thrBits,'Nearest');
left = re.*re+im.*im;
right = thr.*(a.*b);
above = strong & a > 0 & b > 0 & left >= right;
end
