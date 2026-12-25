function [P, M, E1, E2] = stf_metric(x, L, N)
%STF_METRIC Compute STF autocorrelation and normalized moving-window metric.
%   [P,M,E1,E2] = stf_metric(x,L,N)
%   x is the received column vector, L is the window length, and N is
%   the repetition lag. P is the delayed autocorrelation, M is the
%   normalized metric, and E1/E2 are the two window energies.

x = x(:);
nx = numel(x);
if nx == 0 || ~isfinite(L) || ~isfinite(N) || L <= 0 || N < 0
    P = zeros(0,1);
    M = zeros(0,1);
    E1 = zeros(0,1);
    E2 = zeros(0,1);
    return;
end
L = floor(L);
N = floor(N);
if L < 1 || N < 0 || nx < L+N
    P = zeros(0,1);
    M = zeros(0,1);
    E1 = zeros(0,1);
    E2 = zeros(0,1);
    return;
end

sampleCount = nx-L-N+1;
% Positive CFO is preserved by conjugating the earlier, not the later, sample.
productValue = x(1+N:nx).*conj(x(1:nx-N));
productSum = cumsum([0; productValue]);
P = productSum(L+1:L+sampleCount)-productSum(1:sampleCount);

powerValue = abs(x).^2;
powerSum = cumsum([0; powerValue]);
E1 = powerSum(L+1:L+sampleCount)-powerSum(1:sampleCount);
E2 = powerSum(L+N+1: L+N+sampleCount)-powerSum(N+1:N+sampleCount);

M = zeros(sampleCount,1);
maximumE1 = max(E1);
maximumE2 = max(E2);
% Normalization measures correlation strength independent of signal amplitude.
validEnergy = E1 >= 1e-10*maximumE1 & E2 >= 1e-10*maximumE2 & ...
    E1 > 0 & E2 > 0;
M(validEnergy) = abs(P(validEnergy)).^2 ./ (E1(validEnergy).*E2(validEnergy));
M = real(M);
M(~isfinite(M)) = 0;
M = min(max(M,0),1);
end
