function out = deinterleave_bits(in, r_)
%DEINTERLEAVE_BITS Invert the 802.11a interleaver for real-valued data.
% Inputs: in (LLRs or bits), r_ (rate struct). Output: out (same shape).
in = in(:);
Ncbps = r_.Ncbps;
if mod(numel(in),Ncbps) ~= 0
    error('ofdm:badDeinterleave','input length must be a multiple of NCBPS.');
end
s = max(r_.Nbpsc/2,1);
k = (0:Ncbps-1).';
i = (Ncbps/16)*mod(k,16) + floor(k/16);
j = s*floor(i/s) + mod(i + Ncbps - floor(16*i/Ncbps),s);
blocks = reshape(in,Ncbps,[]);
out = zeros(size(blocks));
out(k+1,:) = blocks(j+1,:);
out = out(:);
end
