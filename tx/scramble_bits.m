function out = scramble_bits(bits, seed)
%SCRAMBLE_BITS Scramble or descramble 0/1 bits with the 802.11a length-127 LFSR.
% Inputs: bits (0/1 column), seed (1x7 optional). Output: out (0/1 column).
bits = bits(:);
if any(bits ~= 0 & bits ~= 1)
    error('ofdm:badBits','bits must contain only 0/1 values.');
end
if nargin < 2
    seed = [1 0 1 1 1 0 1];
end
seed = seed(:).';
if numel(seed) ~= 7 || any(seed ~= 0 & seed ~= 1)
    error('ofdm:badSeed','seed must be a 1x7 vector of 0/1 values.');
end

% The register repeats itself after 127 steps, so one period is generated and
% then reused for the whole block.
state = seed;
period = zeros(127,1);
for i = 1:127
    feedback = xor(state(7),state(4));
    period(i) = feedback;
    state = [feedback,state(1:6)];
end
sequence = repmat(period,ceil(numel(bits)/127),1);
out = double(xor(bits,sequence(1:numel(bits))));
end
