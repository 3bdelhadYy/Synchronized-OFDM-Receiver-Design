function [X2, phi] = track_pilot_phase(X, g, v, firstPilotIdx, enabled, p)
%TRACK_PILOT_PHASE Track the common OFDM pilot phase and remove it.
% Inputs: X (64xN), g (64x1), v (64x1), firstPilotIdx, enabled, p.
% Outputs: X2 (64xN), phi (1xN).
X = X(:,:);
N = size(X,2);
X2 = X;
phi = zeros(1,N);
if ~enabled
    return;
end
g = g(:);
v = v(:);
w = zeros(p.Nfft,1);
finiteV = isfinite(v) & v > 0;
w(finiteV) = g(finiteV)./v(finiteV);
w(isfinite(v) & v == 0) = 1;
% g/v weights emphasize reliable pilot observations; all pilots are vectorized.
n = 0:N-1;
pn = p.pilotPolarity(mod(firstPilotIdx+n,127)+1).';
known = pn.*p.pilotVals;
z = sum(w(p.pilotBins).*X(p.pilotBins,:).*conj(known),1);
valid = isfinite(real(z)) & isfinite(imag(z)) & abs(z)>0;
phi(valid) = angle(z(valid));
X2 = X.*exp(-1i*phi);
end
