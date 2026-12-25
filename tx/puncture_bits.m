function out = puncture_bits(coded, r)
%PUNCTURE_BITS Apply rate-2/3 or rate-3/4 puncturing to serial A/B coded bits.
% Inputs: coded (0/1 column), r (rate struct). Output: out (0/1 column).
coded = coded(:);
if mod(numel(coded),2) ~= 0
    error('ofdm:badCodedBits','coded bit count must be a multiple of 2.');
end
if strcmp(r.codeRate,'1/2')
    out = coded;
    return;
end
punc = r.puncVec;
blocks = ceil(numel(coded)/numel(punc));
keep = repmat(punc,blocks,1);
keep = keep(1:numel(coded));
out = coded(logical(keep));
end
