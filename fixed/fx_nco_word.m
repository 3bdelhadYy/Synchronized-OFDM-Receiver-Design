function word = fx_nco_word(angleWord,lag,fx)
%FX_NCO_WORD Phase step per sample from a CORDIC angle measured over "lag".
%   word = fx_nco_word(angleWord,lag,fx)
%   lag is 16 (coarse, STF) or 64 (fine, LTF), a power of two, so the step is
%   the angle shifted right. word is in units of 2^-ncoPhaseBits turn per
%   sample, rounded to nearest. angleWord is in units of 2^-angleBits turn.

word = fx_nearest(angleWord/2^(fx.angleBits+log2(lag)-fx.ncoPhaseBits));
end
