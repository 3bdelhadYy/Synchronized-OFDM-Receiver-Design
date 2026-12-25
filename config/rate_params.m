function r = rate_params(mbps)
%RATE_PARAMS Return modulation and coding parameters for an 802.11a rate.
% Inputs: mbps (one of the eight data rates). Output: r (rate structure).
valid = [6 9 12 18 24 36 48 54];
if ~(isnumeric(mbps) && isscalar(mbps) && ismember(mbps,valid))
    error('ofdm:badRate','mbps must be one of 6, 9, 12, 18, 24, 36, 48, or 54.');
end

r = struct();
r.mbps = mbps;
switch mbps
    case {6,9}
        r.modulation = 'BPSK'; r.Nbpsc = 1;
    case {12,18}
        r.modulation = 'QPSK'; r.Nbpsc = 2;
    case {24,36}
        r.modulation = '16QAM'; r.Nbpsc = 4;
    case {48,54}
        r.modulation = '64QAM'; r.Nbpsc = 6;
end

if mbps == 6 || mbps == 12 || mbps == 24
    r.codeRate = '1/2'; r.codeRateNum = 1/2;
elseif mbps == 48
    r.codeRate = '2/3'; r.codeRateNum = 2/3;
else
    r.codeRate = '3/4'; r.codeRateNum = 3/4;
end

r.Ncbps = 48*r.Nbpsc;
if strcmp(r.codeRate,'1/2')
    r.Ndbps = r.Ncbps/2;
elseif strcmp(r.codeRate,'2/3')
    r.Ndbps = r.Ncbps*2/3;
else
    r.Ndbps = r.Ncbps*3/4;
end

switch r.modulation
    case 'BPSK', r.Kmod = 1;
    case 'QPSK', r.Kmod = 1/sqrt(2);
    case '16QAM', r.Kmod = 1/sqrt(10);
    case '64QAM', r.Kmod = 1/sqrt(42);
end

rateTable = containers.Map([6 9 12 18 24 36 48 54],...
    {[1 1 0 1],[1 1 1 1],[0 1 0 1],[0 1 1 1],[1 0 0 1],...
     [1 0 1 1],[0 0 0 1],[0 0 1 1]});
r.rateBits = rateTable(mbps).';

if mbps == 48
    r.puncVec = [1;1;1;0];
elseif mbps == 9 || mbps == 18 || mbps == 36 || mbps == 54
    r.puncVec = [1;1;1;0;0;1];
else
    r.puncVec = ones(2,1);
end
end
