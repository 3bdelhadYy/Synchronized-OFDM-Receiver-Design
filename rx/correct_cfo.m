function y = correct_cfo(x, dfHz, fs)
%CORRECT_CFO Compensate a received signal for carrier frequency offset.
%   y = correct_cfo(x,dfHz,fs)
%   x is the received vector, dfHz is the offset in Hz, and fs is the sample rate.

x = x(:);
if isempty(x) || ~isfinite(dfHz)
    y = x;
    return;
end
if ~isfinite(fs) || fs <= 0
    y = x;
    return;
end
n = (0:numel(x)-1).';
y = x.*exp(-1i*2*pi*dfHz*n/fs);
end
