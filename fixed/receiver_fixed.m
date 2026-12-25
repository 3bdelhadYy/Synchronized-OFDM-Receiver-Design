function res = receiver_fixed(x,cfg,p,fx)
%RECEIVER_FIXED Receiver with fixed-point synchronization and CFO correction.
%   res = receiver_fixed(x,cfg,p,fx)
%   Same chain and same result fields as receiver; fx = fixed_config().
%   Everything up to and including the CFO correction and the CP timing is
%   integer arithmetic. The FFT and later steps (demod_decode) are floating
%   point. Extra fields: res.overflow (saturation count per signal) and
%   res.overflowCount (their total).

if nargin < 4
    fx = fixed_config();
end
x = x(:);
res = struct('ok',false,'status','no_packet','det',[],'cfoCoarse',[], ...
    'cfoFine',[],'cfoTotal',[],'yCoarse',[],'yFine',[],'ltf',[],'H',[], ...
    'noiseVar',[],'signal',[],'cp',[],'signalStart',[],'dataStart',[], ...
    'Yraw',[],'Xeq',[],'g',[],'v',[],'phi',[],'mbps',[], ...
    'lengthOctets',[],'data',[],'psduBits',[]);
overflow = struct('input',0,'stfCorr',0,'stfEnergy',0,'cfoSum',0, ...
    'ncoCoarse',0,'ltfCorr',0,'ltfEnergy',0,'fineCorr',0,'fineEnergy',0, ...
    'ncoFine',0,'cpSum',0);
res.overflow = overflow;
res.overflowCount = 0;

[xq,overflow.input] = fx_quantize_input(x,fx);
% Integer value of an amplitude of 1.0 at the receiver input.
inputUnit = fx.inputGain*2^(fx.inputBits-1);
outputUnit = inputUnit*2^fx.ncoGuardBits;

% 1. Packet detection.
[res.det,plateauSum,detSat] = fx_det_packet(xq,cfg,fx);
overflow.stfCorr = detSat.stfCorr;
overflow.stfEnergy = detSat.stfEnergy;
overflow.cfoSum = detSat.cfoSum;
res.det.P = res.det.P/inputUnit^2;
if ~res.det.found
    res = add_counts(res,overflow);
    return;
end

% 2. Coarse CFO (CORDIC) and a first NCO pass for timing and fine estimation.
[angleCoarse,ok] = fx_cordic_angle(plateauSum,fx);
coarseWord = fx_nco_word(angleCoarse,16,fx);
% The frequency really applied, including the NCO quantization.
res.cfoCoarse = coarseWord/2^fx.ncoPhaseBits*p.fs;
if ~ok
    res.cfoCoarse = NaN;
end
[yCoarse,overflow.ncoCoarse] = fx_nco_rotate(xq,coarseWord,fx);
res.yCoarse = yCoarse/outputUnit;

% 3. LTF timing, same search range as receiver.
searchRange = [res.det.plateauStart+64, res.det.plateauEnd+192];
[ltf,overflow.ltfCorr,overflow.ltfEnergy] = fx_ltf_timing(yCoarse,searchRange,cfg,p,fx);
res.status = 'no_ltf';
if ~ltf.found
    res = add_counts(res,overflow);
    return;
end

% 4. Fine CFO from the two LTF symbols.
last = ltf.ltf1Start+2*p.Nfft-1;
if last > numel(yCoarse)
    res = add_counts(res,overflow);
    return;
end
yBits = fx.inputBits+1+fx.ncoGuardBits;
[fineSum,~,~,overflow.fineCorr,overflow.fineEnergy] = ...
    fx_lag_corr(yCoarse(ltf.ltf1Start:last),p.Nfft,p.Nfft,yBits);
[angleFine,ok] = fx_cordic_angle(fineSum,fx);
if ~ok
    res = add_counts(res,overflow);
    return;
end
res.ltf = ltf;
res.cfoFine = angleFine/2^fx.angleBits/p.Nfft*p.fs;

% One combined NCO word applied to the original samples: one table lookup and
% one rounding of the samples. The fine angle was measured after the coarse
% word, so it is added to that word, not to the unrounded coarse angle.
word = coarseWord+fx_nco_word(angleFine,p.Nfft,fx);
res.cfoTotal = word/2^fx.ncoPhaseBits*p.fs;
[yFine,overflow.ncoFine] = fx_nco_rotate(xq,word,fx);
res.yFine = yFine/outputUnit;

% 5. CP timing in integers, then the floating-point back end.
[res.cp,overflow.cpSum] = time_from_cp(yFine,ltf.ltf1Start+2*p.Nfft,cfg,p,fx);
res = demod_decode(res,cfg,p);
res = add_counts(res,overflow);
end

function [s,nSat] = time_from_cp(y,nominalStart,cfg,p,fx)
% Same choice of averaging length as demod_decode, in integer arithmetic.
nSat = 0;
switch lower(cfg.cpMode)
    case 'off'
        s = struct('offset',0,'offsets',[],'metric',[], ...
            'symStart',nominalStart,'nUsed',0,'valid',false);
    case 'first'
        [s,nSat] = fx_cp_timing(y,nominalStart,1,cfg,p,fx);
    case 'multi'
        [s,nSat] = fx_cp_timing(y,nominalStart,8,cfg,p,fx);
    otherwise
        error('ofdm:badCpMode','cpMode must be ''off'', ''first'' or ''multi''.');
end
end

function res = add_counts(res,overflow)
res.overflow = overflow;
res.overflowCount = sum(cell2mat(struct2cell(overflow)));
end
