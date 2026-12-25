function coded = conv_encode(bits)
%CONV_ENCODE Encode bits with the 802.11a rate-1/2 convolutional code.
% Inputs: bits (0/1 column). Output: coded (0/1 column).
bits = bits(:);
if any(bits ~= 0 & bits ~= 1)
    error('ofdm:badBits','bits must contain only 0/1 values.');
end
trellis = poly2trellis(7,[133 171]);
coded = convenc(bits,trellis);
coded = coded(:);
end
