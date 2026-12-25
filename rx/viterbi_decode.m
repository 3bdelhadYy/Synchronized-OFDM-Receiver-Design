function bits = viterbi_decode(llr, terminated)
%VITERBI_DECODE Decode punctured 802.11a trellis LLRs with VitDec.
% Inputs: llr (soft values), terminated (true for term, false for trunc).
% Output: bits (numel(llr)/2 x1).
llr = llr(:);
if numel(llr) < 2
    bits = zeros(0,1);
    return;
end
trellis = poly2trellis(7,[133 171]);
mode = 'term';
if ~terminated
    mode = 'trunc';
end
tb = min(96,floor(numel(llr)/2));
tb = max(tb,1);
decoded = vitdec(llr,trellis,tb,mode,'unquant');
decoded = decoded(:);
bits = double(decoded(1:floor(numel(llr)/2)));
end
