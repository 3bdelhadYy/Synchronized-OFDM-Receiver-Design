function out = depuncture_bits(in, r_)
%DEPUNCTURE_BITS Insert 0 LLRs at punctured positions in A/B coded order.
% Inputs: in (coded LLR/bit stream), r_ (rate struct). Output: out.
in = in(:);
if strcmp(r_.codeRate,'1/2')
    out = in;
    return;
end
punc = r_.puncVec;
nBlocks = ceil(numel(in)/sum(punc));
mask = repmat(punc(:)==1,nBlocks,1);
out = zeros(numel(mask),1);
keepIdx = find(mask);
keepIdx = keepIdx(1:min(numel(in),numel(keepIdx)));
out(keepIdx) = in(1:numel(keepIdx));
end
