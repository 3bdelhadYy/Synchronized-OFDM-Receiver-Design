function agcCfg = agc_config()
%AGC_CONFIG Default settings of the automatic gain control.
%   agcCfg = agc_config()
%   0 dBFS means mean(|sample|^2) = fullScale^2 = 1: the complex RMS equals the
%   full scale of 1 that I and Q each have separately (a full-scale complex
%   tone). The AGC output is already at converter scale, so receiver_fixed must
%   be called on it with fx.inputGain = 1. The reasons behind the values are in
%   docs/AGC.md.

agcCfg = struct();

% Output level (dBFS). Full scale is 15 dB above the I or Q RMS: room for OFDM peaks.
agcCfg.targetDb = -12;
% Converter full scale (amplitude, linear), per I and Q component.
agcCfg.fullScale = 1;
% 1: clip the output at full scale like the converter, 0: do not clip.
agcCfg.saturate = 1;

% Power estimate: mean over blocks of this many samples. 16 is one STF period,
% so every STF block has the same power.
agcCfg.blockLen = 16;
% Added to the power before the logarithm (linear), so that zero input is safe.
agcCfg.powerMin = 1e-12;

% Fraction of the dB error corrected per block (stable for 0 < loopGain < 2).
agcCfg.loopGain = 1;
% Gain limits and gain before the first block (dB).
agcCfg.minGainDb = -20;
agcCfg.maxGainDb = 50;
agcCfg.initialGainDb = 0;

% A block with more than this fraction of clipped I/Q values (0 to 1) hides the
% true level, so the gain is lowered by at least clipStepDb (dB).
agcCfg.clipFraction = 0.25;
agcCfg.clipStepDb = 24;

% Gain updates (blocks) after a new signal was seen; then the gain is frozen.
agcCfg.acquireBlocks = 3;
% A block this much stronger than the frozen level (dB) starts a new acquisition.
% Half of it is enough for a block that is heavily clipped (see clipFraction).
agcCfg.attackDb = 6;
% While frozen, the reference may follow a weaker rise by this much per block (dB).
% A packet too weak to trigger at its start then cannot trigger in its data part.
agcCfg.refRiseDb = 1;
% The gain is released after releaseBlocks blocks in a row that are releaseDb
% (dB) weaker than the frozen level, which means that the packet has ended.
agcCfg.releaseDb = 6;
agcCfg.releaseBlocks = 4;
end
