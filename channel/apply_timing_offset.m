function y = apply_timing_offset(x,nBefore,nAfter)
%APPLY_TIMING_OFFSET Add zero samples before and after a signal.
% Inputs: x (column), nBefore, nAfter. Output: y (complex column).
x = x(:);
if ~isnumeric(nBefore) || ~isscalar(nBefore) || nBefore < 0 || nBefore ~= round(nBefore)
    error('channel:badTiming','nBefore must be a nonnegative integer.');
end
if ~isnumeric(nAfter) || ~isscalar(nAfter) || nAfter < 0 || nAfter ~= round(nAfter)
    error('channel:badTiming','nAfter must be a nonnegative integer.');
end
y = [zeros(nBefore,1);x;zeros(nAfter,1)];
end
