function out = interleave_bits(bits, r)
%INTERLEAVE_BITS Interleave coded bits in NCBPS-sized 802.11a blocks.
% Inputs: bits (0/1 column), r (rate struct). Output: out (0/1 column).
bits = bits(:);
Ncbps = r.Ncbps;
if mod(numel(bits),Ncbps) ~= 0
    error('ofdm:badInterleave','bit count must be a multiple of NCBPS.');
end
s = max(r.Nbpsc/2,1);
k = (0:Ncbps-1).';
i = (Ncbps/16)*mod(k,16) + floor(k/16);
j = s*floor(i/s) + mod(i + Ncbps - floor(16*i/Ncbps),s);
permutation = j+1;
blocks = reshape(bits,Ncbps,[]);
% Map input k to destination j, since Eq. 15 and Eq. 16 define j from k.
out = zeros(size(blocks));
out(permutation,:) = blocks;
out = out(:);
end
