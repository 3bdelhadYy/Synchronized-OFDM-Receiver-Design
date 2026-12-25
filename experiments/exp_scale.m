function score = exp_scale(scale, value)
%EXP_SCALE Scores 1 to 5 by the common scales of docs/DECISIONS.md.
%   A: value is a failure rate (0..1); excess over the best in percentage points.
%   B: value is a cost; ratio to the cheapest.
%   C: value is an RMS error; ratio to the best.
%   D: value is an SNR in dB; loss against the best.
value = value(:);
switch scale
    case 'A', x = 100*(value-min(value)); limit = [0.5 2 5 20];
    case 'B', x = value/min(value);       limit = [1.25 2 3 5];
    case 'C', x = value/min(value);       limit = [1.1 1.5 2 4];
    case 'D', x = value-min(value);       limit = [0.25 0.5 1 2];
    otherwise, error('exp:scale','Unknown scale %s.',scale);
end
score = 5-sum(x > limit+1e-9,2);
score(isnan(x)) = 1;
end
