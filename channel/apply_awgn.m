function [y,noiseVar] = apply_awgn(x,snrDb,sigPower,stream)
%APPLY_AWGN Add complex white Gaussian noise at the requested total-noise variance.
% Inputs: x, snrDb, sigPower, optional stream. Output: y and noiseVar.
x = x(:);
if ~isnumeric(snrDb) || ~isscalar(snrDb) || isnan(snrDb) || isinf(snrDb) && snrDb < 0
    error('channel:badSnr','snrDb must be a scalar.');
end
if ~isnumeric(sigPower) || ~isscalar(sigPower) || ~isfinite(sigPower) || sigPower < 0
    error('channel:badPower','sigPower must be a finite nonnegative scalar.');
end
if nargin < 4
    stream = [];
end

if isinf(snrDb)
    noiseVar = 0;
    y = x;
else
    noiseVar = sigPower/10^(snrDb/10);
    if isempty(stream)
        % Independent I and Q noise components share half the total variance.
        noise = (randn(size(x))+1i*randn(size(x)))*sqrt(noiseVar/2);
    else
        noise = (randn(stream,size(x,1),1)+1i*randn(stream,size(x,1),1))*sqrt(noiseVar/2);
    end
    y = x+noise;
end
y = y(:);
end
