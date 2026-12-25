function y = apply_multipath(x,h)
%APPLY_MULTIPATH Apply a finite-length complex channel impulse response.
% Inputs: x (column), h (complex tap column). Output: y (complex column).
x = x(:);
h = h(:);
if isempty(h) || any(~isfinite(h)) || h(1)==0
    error('channel:badH','h must be a nonempty complex column vector with a nonzero first tap.');
end
y = conv(x,h);
y = y(:);
end
