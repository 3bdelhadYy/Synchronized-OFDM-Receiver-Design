function s = tx_stf(p)
%TX_STF Generate the 160-sample 802.11a short training field.
% Inputs: p (OFDM parameter structure). Output: s (complex column).
sTime = ifft(p.stfFreq);
period = sTime(1:16);
s = repmat(period,10,1);
s = s(:);
end
