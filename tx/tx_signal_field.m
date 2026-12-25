function [x,bits,syms] = tx_signal_field(mbps,lengthOctets,p)
%TX_SIGNAL_FIELD Encode and modulate the 24-bit 802.11a SIGNAL OFDM symbol.
% Inputs: mbps (data rate), lengthOctets, p (OFDM parameters).
% Outputs: x (80-sample complex column), bits (24x1), syms (48x1).
r = rate_params(mbps);
if ~isnumeric(lengthOctets) || ~isscalar(lengthOctets) || lengthOctets < 1 || lengthOctets > 4095 || lengthOctets ~= round(lengthOctets)
    error('ofdm:badLength','lengthOctets must be an integer from 1 to 4095.');
end
lengthBits = bitget(lengthOctets,1:12).';
bits = [r.rateBits;0;lengthBits;0;zeros(6,1)];
bits(18) = mod(sum(bits(1:17)),2);
coded = conv_encode(bits);
rSignal = rate_params(6);
coded = puncture_bits(coded,rSignal);
interleaved = interleave_bits(coded,rSignal);
syms = map_symbols(interleaved,rSignal);
[x,~] = ofdm_modulate(reshape(syms,48,1),0,p);
bits = bits(:);
syms = syms(:);
end
