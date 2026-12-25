function s = tx_ltf(p)
%TX_LTF Generate the 160-sample 802.11a long training field.
% Inputs: p (OFDM parameter structure). Output: s (complex column).
lTime = ifft(p.ltfFreq);
s = [lTime(end-p.ltfGi+1:end);lTime;lTime];
s = s(:);
end
