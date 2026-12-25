function d = decode_data(X48, g48, v48, mbps, lengthOctets)
%DECODE_DATA Decode and descramble an 802.11a DATA field.
% Inputs: X48 (48xN), g48 (48x1), v48 (48x1), mbps, lengthOctets.
% Output: d (ok, psduBits, seed, llr).
d = struct('ok',false,'psduBits',zeros(0,1),'seed',zeros(1,7),'llr',[]);
if ~isnumeric(lengthOctets) || ~isscalar(lengthOctets) || lengthOctets < 1
    return;
end
r = rate_params(mbps);
llr = demap_symbols(X48,g48(:),v48(:),r);
llr = deinterleave_bits(llr,r);
dep = depuncture_bits(llr,r);
nNeeded = 16+8*lengthOctets+6;
if size(X48,2)*r.Ndbps < nNeeded || numel(dep) < 2*nNeeded
    d.llr = llr;
    return;
end
% Stop at the scrambled tail; scrambling pad bits after it prevents a zero tail.
dep = dep(1:2*nNeeded);
decoded = viterbi_decode(dep,true);
unscrambledWindow = decoded(1:nNeeded);
[descrambled,seed,seedOk] = descramble_data(unscrambledWindow);
d.llr = llr;
d.seed = seed;
d.psduBits = descrambled(17:16+8*lengthOctets);
d.ok = seedOk;
end
