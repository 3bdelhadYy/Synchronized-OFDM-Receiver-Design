function octets = bits_to_octets(bits)
%BITS_TO_OCTETS Convert LSB-first bits to an octet column vector.
% Inputs: bits (0/1 column). Output: octets (byte column).
bits = bits(:);
if mod(numel(bits),8) ~= 0 || any(bits ~= 0 & bits ~= 1)
    error('ofdm:badBits','bits must contain 0/1 values with a length divisible by 8.');
end
matrix = reshape(bits,8,[]);
octets = sum(matrix .* (2.^(0:7)).',1).';
end
