function [bits, seed, ok] = descramble_data(scrambled)
%DESCRAMBLE_DATA Recover the LFSR seed and descramble data.
% Inputs: scrambled (0/1 column). Outputs: bits, seed (1x7), ok.
scrambled = scrambled(:);
bits = zeros(size(scrambled));
seed = zeros(1,7);
ok = false;
if numel(scrambled) < 7
    return;
end
if any(scrambled ~= 0 & scrambled ~= 1)
    return;
end
% The first seven outputs are also the LFSR outputs for zero SERVICE bits.
% State after seven steps is [o7 o6 o5 o4 o3 o2 o1]; reverse each step.
state = scrambled(7:-1:1);
for i = 1:7
    previous = [state(2:7); xor(state(1),state(5))];
    state = previous;
end
seed = state(:).';
ok = ~all(seed==0);
if ok
    bits = scramble_bits(scrambled,seed);
end
end
