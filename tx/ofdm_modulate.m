function [x, grid] = ofdm_modulate(dataSyms, firstPilotIdx, p)
%OFDM_MODULATE Map 48 data symbols and pilots to 64-bin OFDM symbols with CP.
% Inputs: dataSyms (48xN), firstPilotIdx (0-based), p (OFDM parameters).
% Outputs: x (complex column), grid (64xN FFT bins).
if size(dataSyms,1) ~= 48
    error('ofdm:badDataSyms','dataSyms must be a 48-by-N matrix.');
end
N = size(dataSyms,2);
grid = zeros(p.Nfft,N);
grid(p.dataBins,:) = dataSyms;
polarity = p.pilotPolarity;
for n = 0:N-1
    % Pilot polarity repeats every 127 symbols, starting at p0 for SIGNAL.
    pn = polarity(mod(firstPilotIdx+n,127)+1);
    grid(p.pilotBins,n+1) = pn*p.pilotVals;
end

x = zeros(p.Nsym*N,1);
for n = 1:N
    timeSym = ifft(grid(:,n));
    symbol = [timeSym(end-p.Ncp+1:end);timeSym];
    x((n-1)*p.Nsym+1:n*p.Nsym) = symbol;
end
x = x(:);
end
