function fx = fixed_config()
%FIXED_CONFIG Default word lengths of the fixed-point synchronizer.
%   fx = fixed_config()
%   "sW.F" means signed, W bits, F of them fraction bits. The analysis behind
%   every value is in docs/FIXED_POINT.md.

fx = struct();

% Input samples: sB.(B-1), B = inputBits, round to nearest, saturate.
fx.inputBits = 8;
% Input scaling: inputGain is the gain from the units of x to converter full
% scale. Full scale (1.0) is the largest I or Q value, each converter alone.
% It is the analog gain ahead of the ADC, not digital arithmetic.
%   x from the simulator (default): puts the nominal transmitter level,
%     RMS sqrt(52)/64, at -12 dBFS, i.e. mean(I^2+Q^2) = 10^(-12/10).
%   x from agc(): set fx.inputGain = 1, the AGC has already scaled it.
fx.inputGain = 10^(-12/20)/(sqrt(52)/64);

% NCO. Phase accumulator: unsigned ncoPhaseBits, wraps (modulo one turn).
fx.ncoPhaseBits = 24;
% Table address: top ncoTableBits of the phase (truncation). The truncation
% error of the first pass can bias the fine CFO by up to fs/(64*2^bits).
fx.ncoTableBits = 12;
% Table entries: sA.(A-2), A = ncoAmpBits, so that +1 and -1 are exact.
fx.ncoAmpBits = 8;
% Corrected samples: s(B+1+g).(B-1+g), g = ncoGuardBits, round to nearest,
% saturate. The +1 integer bit holds the factor sqrt(2) of a rotation.
fx.ncoGuardBits = 2;

% CORDIC: number of iterations and data path sC.0 (input normalized, floor).
fx.cordicIter = 8;
fx.cordicBits = 20;
% Angle: sA.0 in units of 2^-angleBits turn, range [-half turn, half turn), wraps.
fx.angleBits = 24;
% CFO phasor sum: at most 2^cfoSumLog2 terms of the plateau are added.
fx.cfoSumLog2 = 9;

% Decision multipliers: P, E1, E2 are block-normalized to sD.0 (floor).
fx.detBits = 18;
% Detection threshold constant: unsigned, thrBits fraction bits, nearest.
fx.thrBits = 10;

% Energy floor of the detector: a window is accepted only if E1 and E2 are each
% at least detMinPower*L, i.e. a mean sample power of detMinPower in LSB^2.
% Without it, sparse noise of a few +-1 LSB samples correlates by chance and is
% detected. 1 LSB^2 is about 8 dB above the quantization noise (1/6 LSB^2).
fx.detMinPower = 1;

% LTF reference samples: sR.(R+1), nearest (largest reference part is 0.16).
fx.refBits = 8;
% LTF window energy is block-normalized below 2^energyBits (floor).
fx.energyBits = 18;
% Normalized metrics rho: unsigned, rhoBits fraction bits, floor, clipped to 1.
fx.rhoBits = 16;
% First-path ratio constant: unsigned, ratioBits fraction bits, nearest.
fx.ratioBits = 8;
end
