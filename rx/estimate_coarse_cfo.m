function dfHz = estimate_coarse_cfo(P, idx, p)
%ESTIMATE_COARSE_CFO Estimate coarse CFO from STF autocorrelation values.
%   dfHz = estimate_coarse_cfo(P,idx,p)
%   P is the STF correlation vector, idx selects samples, and p is ofdm_params().

P = P(:);
idx = idx(:);
idx = idx(idx >= 1 & idx <= numel(P));
if isempty(idx)
    dfHz = NaN;
    return;
end

sumP = sum(P(idx));
if ~isfinite(real(sumP)) || ~isfinite(imag(sumP)) || abs(sumP) == 0
    dfHz = NaN;
    return;
end
% The phase of sum(P) gives the CFO sign and magnitude for lag 16.
dfHz = p.fs/(2*pi*16)*angle(sumP);
end
