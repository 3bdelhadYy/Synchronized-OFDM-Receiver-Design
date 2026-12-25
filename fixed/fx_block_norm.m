function [P,E1,E2] = fx_block_norm(P,E1,E2,bits)
%FX_BLOCK_NORM Shift P, E1 and E2 right by one common amount (floor).
%   [P,E1,E2] = fx_block_norm(P,E1,E2,bits)
%   The shift makes max(E1,E2) fit a signed word of the given length. |P| is
%   never larger than that (Cauchy-Schwarz), so all three fit the multipliers,
%   and the ratio |P|^2/(E1*E2) keeps its value. In hardware: a leading-one
%   detector and a barrel shifter.

% The second output of log2 is the bit length of a positive integer.
[~,len] = log2(max(E1,E2));
divisor = 2.^max(len-(bits-1),0);
P = floor(P./divisor);
E1 = floor(E1./divisor);
E2 = floor(E2./divisor);
end
