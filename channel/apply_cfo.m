function y = apply_cfo(x,dfHz,fs)
%APPLY_CFO Apply a frequency-offset phase ramp to a baseband signal.
% Inputs: x (column), dfHz, fs. Output: y (complex column).
x = x(:);
if ~isnumeric(dfHz) || ~isscalar(dfHz) || ~isfinite(dfHz)
    error('channel:badCfo','dfHz must be a finite scalar.');
end
if ~isnumeric(fs) || ~isscalar(fs) || ~isfinite(fs) || fs <= 0
    error('channel:badFs','fs must be a positive finite scalar.');
end
n = (0:numel(x)-1).';
y = x.*exp(1i*2*pi*dfHz*n/fs);
y = y(:);
end
