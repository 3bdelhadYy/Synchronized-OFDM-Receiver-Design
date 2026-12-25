function [xq,nSat] = fx_quantize_input(x,fx)
%FX_QUANTIZE_INPUT Model of the ADC: received samples to integers sB.(B-1).
%   [xq,nSat] = fx_quantize_input(x,fx)
%   x is the received signal (double). xq holds complex integers; the sample
%   value is xq/2^(B-1) of full scale. nSat counts clipped real/imag parts.

v = x(:)*(fx.inputGain*2^(fx.inputBits-1));
[xq,nSat] = fx_saturate(fx_nearest(complex(real(v),imag(v))),fx.inputBits);
end
