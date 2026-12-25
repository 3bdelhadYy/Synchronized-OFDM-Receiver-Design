function bits = octets_to_bits(octets)
%OCTETS_TO_BITS Convert an octet column vector to LSB-first bits.
% Inputs: octets (byte values). Output: bits (LSB-first 0/1 column).
octets = octets(:);
if isempty(octets) || any(~isfinite(octets)) || any(octets < 0) || any(octets > 255) || any(octets ~= round(octets))
    error('ofdm:badOctets','octets must contain integer byte values from 0 to 255.');
end
octets = double(octets);
matrix = bitget(repmat(octets(:),1,8),repmat(1:8,numel(octets),1));
bits = reshape(matrix.',[],1);
end
