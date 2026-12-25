function [x,info] = tx_packet(psduBits,mbps,seed)
%TX_PACKET Build a complete 802.11a preamble, SIGNAL field, and DATA field.
% Inputs: psduBits (0/1 column), mbps (rate), optional seed (1x7).
% Outputs: x (complex column), info (packet field structure).
if nargin < 3
    seed = [1 0 1 1 1 0 1];
end
psduBits = psduBits(:);
if mod(numel(psduBits),8) ~= 0 || numel(psduBits) < 8 || numel(psduBits) > 4095*8
    error('ofdm:badPsdu','psduBits must be a 1-to-4095-octet 0/1 column vector.');
end
if any(psduBits ~= 0 & psduBits ~= 1)
    error('ofdm:badPsdu','psduBits must contain only 0/1 values.');
end
seed = seed(:).';
if numel(seed) ~= 7 || any(seed ~= 0 & seed ~= 1)
    error('ofdm:badSeed','seed must be a 1x7 vector of 0/1 values.');
end

p = ofdm_params();
r = rate_params(mbps);
lengthOctets = numel(psduBits)/8;
messageBits = 16 + 8*lengthOctets + 6;
Nsym = ceil(messageBits/r.Ndbps);
Ndata = Nsym*r.Ndbps;
Npad = Ndata-messageBits;

service = zeros(16,1);
tail = zeros(6,1);
pad = zeros(Npad,1);
dataBits = [service;psduBits;tail;pad];

scrambledBits = scramble_bits(dataBits,seed);
tailStart = 16 + numel(psduBits) + 1;
% Unscramble the six tail locations so they force the encoder to zero state.
scrambledBits(tailStart:tailStart+5) = 0;

codedBits = conv_encode(scrambledBits);
codedBits = puncture_bits(codedBits,r);
interleavedBits = interleave_bits(codedBits,r);
dataSyms = map_symbols(interleavedBits,r);
dataSyms = reshape(dataSyms,r.Ncbps/r.Nbpsc,Nsym);
[dataTime,grid] = ofdm_modulate(dataSyms,1,p);

[signalTime,signalBits,~] = tx_signal_field(mbps,lengthOctets,p);
stf = tx_stf(p);
ltf = tx_ltf(p);
x = [stf;ltf;signalTime;dataTime];
x = x(:);

info = struct();
info.rate = mbps;
info.seed = seed(:);
info.lengthOctets = lengthOctets;
info.Nsym = Nsym;
info.psduBits = psduBits;
info.signalBits = signalBits;
info.dataBits = dataBits;
info.scrambledBits = scrambledBits;
info.codedBits = codedBits;
info.interleavedBits = interleavedBits;
info.dataSyms = dataSyms;
info.grid = grid;
info.stfStart = 1;
info.ltfStart = 161;
info.ltf1Start = 193;
info.ltf2Start = 257;
info.signalStart = 321;
info.dataStart = 401;
end
