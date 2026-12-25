function s = decode_signal(X48, g48, v48, p)
%DECODE_SIGNAL Decode the 24-bit 802.11a SIGNAL field.
% Inputs: X48 (48x1), g48 (48x1), v48 (48x1), p (OFDM parameters).
% Output: s (status and decoded SIGNAL fields).
s = struct('ok',false,'mbps',0,'lengthOctets',0,'Nsym',0,'bits',zeros(24,1));
X48 = X48(:,:);
if ~isstruct(p) || size(X48,1) ~= 48 || size(X48,2) ~= 1
    return;
end
llr = demap_symbols(X48,g48(:),v48(:),rate_params(6));
bits = deinterleave_bits(llr,rate_params(6));
depunctured = depuncture_bits(bits,rate_params(6));
decoded = viterbi_decode(depunctured,true);
if numel(decoded) < 24
    s.bits = decoded;
    return;
end
s.bits = decoded(1:24);
rateBits = s.bits(1:4);
validRates = [6 9 12 18 24 36 48 54];
mbps = 0;
for rate = validRates
    r = rate_params(rate);
    if isequal(rateBits,r.rateBits)
        mbps = rate;
        break;
    end
end
lengthOctets = sum(s.bits(6:17).'.*(2.^(0:11)));
s.mbps = mbps;
s.lengthOctets = round(lengthOctets);
if mbps ~= 0
    r = rate_params(mbps);
    s.Nsym = ceil((16+8*s.lengthOctets+6)/r.Ndbps);
end
evenParity = mod(sum(s.bits(1:17)),2) == s.bits(18);
% Terminated Viterbi forces the tail, so it is not a receive-field test.
s.ok = mbps ~= 0 && evenParity && s.lengthOctets >= 1;
end
