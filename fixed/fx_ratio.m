function q = fx_ratio(c,ea,eb,fx)
%FX_RATIO floor(|c|^2 * 2^rhoBits / (ea*eb)), clipped to 1.0; 0 if ea*eb = 0.
%   q = fx_ratio(c,ea,eb,fx)
%   c: complex integers, ea/eb: non-negative integers (scalar or same size).
%   In hardware one sequential divider (see fixed/ref/ref_divide.m).

num = (real(c).^2+imag(c).^2)*2^fx.rhoBits;
den = ea.*eb.*ones(size(num));
assert(all(num(:) < 2^53) && all(den(:) < 2^53),'fixed:notExact','Ratio is not exact.');
q = zeros(size(num));
ok = den > 0;
% Remove the remainder first: the division is then exact, so floor is exact.
q(ok) = (num(ok)-mod(num(ok),den(ok)))./den(ok);
q = min(q,2^fx.rhoBits);
end
