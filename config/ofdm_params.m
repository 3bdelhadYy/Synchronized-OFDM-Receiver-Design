function p = ofdm_params()
%OFDM_PARAMS Return the fixed 802.11a OFDM parameter structure.
% Inputs: none. Output: p (OFDM parameter structure).
p = struct();
p.fs = 20e6;
p.Nfft = 64;
p.Ncp = 16;
p.Nsym = 80;

p.dataSc = setdiff((-26:-1).', [-21;-7]);
p.dataSc = [p.dataSc; setdiff((1:26).', [7;21])];
p.dataSc = sort(p.dataSc);
p.pilotSc = [-21;-7;7;21];
p.pilotVals = [1;1;1;-1];

% Clause 17.3.5.9: generate p_n from the all-ones scrambler state.
scramblerOutput = scramble_bits(zeros(127,1), ones(1,7));
p.pilotPolarity = 1-2*scramblerOutput;

p.activeSc = sort([p.dataSc;p.pilotSc]);
p.dataBins = mod(p.dataSc,p.Nfft) + 1;
p.pilotBins = mod(p.pilotSc,p.Nfft) + 1;
p.activeBins = mod(p.activeSc,p.Nfft) + 1;

p.stfFreq = zeros(p.Nfft,1);
p.ltfFreq = zeros(p.Nfft,1);
kList = -26:26;
kStf = kList(mod(kList,4)==0 & kList~=0);
sVals = [1+1i,-1-1i,1+1i,-1-1i,-1-1i,1+1i,-1-1i,-1-1i,1+1i,1+1i,1+1i,1+1i];
for i = 1:numel(kStf)
    p.stfFreq(mod(kStf(i),64)+1) = sqrt(13/6)*sVals(i);
end

ltfVals = [1 1 -1 -1 1 1 -1 1 -1 1 1 1 1 1 1 -1 -1 1 1 -1 1 -1 1 1 1 1 ...
    0 1 -1 -1 1 1 -1 1 -1 1 -1 -1 -1 -1 -1 1 1 -1 -1 1 -1 1 -1 1 1 1 1];
for i = 1:numel(kList)
    p.ltfFreq(mod(kList(i),64)+1) = ltfVals(i);
end

p.stfLen = 160;
p.ltfLen = 160;
p.ltfGi = 32;
p.preambleLen = 320;
end
