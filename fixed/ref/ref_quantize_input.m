function [xq,nSat] = ref_quantize_input(x,fx)
%REF_QUANTIZE_INPUT fi reference of fx_quantize_input.
%   [xq,nSat] = ref_quantize_input(x,fx); xq: stored integers as double.

v = x(:)*fx.inputGain;
B = fx.inputBits;
[re,nRe] = ref_cast(real(v),B,B-1,'Nearest');
[im,nIm] = ref_cast(imag(v),B,B-1,'Nearest');
xq = complex(ref_int(re),ref_int(im));
nSat = nRe+nIm;
end
