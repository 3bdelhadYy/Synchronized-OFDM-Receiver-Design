function word = ref_nco_word(angleWord,lag,fx)
%REF_NCO_WORD fi reference of fx_nco_word.
%   word = ref_nco_word(angleWord,lag,fx)

A = fx.angleBits;
angle = fi(angleWord,1,A,0);
% Moving the binary point divides by 2^shift; the cast then rounds once.
shift = A+log2(lag)-fx.ncoPhaseBits;
scaled = reinterpretcast(angle,numerictype(1,A,shift));
word = ref_int(ref_cast(scaled,fx.ncoPhaseBits+8,0,'Nearest'));
end
