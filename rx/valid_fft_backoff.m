function b = valid_fft_backoff(channelLen, p)
%VALID_FFT_BACKOFF Return ISI-free FFT back-off offsets into the CP.
%   b = valid_fft_backoff(channelLen,p)
%   channelLen is the channel impulse response length.

if ~isfinite(channelLen) || channelLen < 1
    b = zeros(0,1);
    return;
end
channelLen = floor(channelLen);
maximumBackoff = p.Ncp-(channelLen-1);
if maximumBackoff < 0
    b = zeros(0,1);
    return;
end
b = (0:maximumBackoff).';
end
