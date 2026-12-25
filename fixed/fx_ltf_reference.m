function ref = fx_ltf_reference(p,fx)
%FX_LTF_REFERENCE Quantized 64-sample LTF symbol, integers sR.(R+1).
%   ref = fx_ltf_reference(p,fx). A ROM in hardware.

ref = fx_saturate(fx_nearest(ifft(p.ltfFreq(:))*2^(fx.refBits+1)),fx.refBits);
end
