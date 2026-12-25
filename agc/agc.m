function [y, gainDb] = agc(x, agcCfg)
%AGC Block-wise feedback automatic gain control with gain freeze.
%   [y,gainDb] = agc(x,agcCfg)
%   x is the received column vector, agcCfg = agc_config() (the default). y is
%   the scaled (and, if agcCfg.saturate, clipped) signal and gainDb the gain in
%   dB applied to every sample. The gain of a sample depends only on earlier
%   blocks. It adapts for a few blocks after a signal appears, is then frozen so
%   that the STF correlation and the channel estimate are not disturbed, and is
%   released when the signal disappears.

if nargin < 2
    agcCfg = agc_config();
end
x = x(:);
y = zeros(size(x));
gainDb = zeros(size(x));

% blocksLeft > 0 means adapting, 0 means frozen. refDb is the input level that
% the present gain was set for.
state = struct('gainDb',limit_gain(agcCfg.initialGainDb,agcCfg), ...
    'refDb',Inf,'blocksLeft',agcCfg.acquireBlocks,'quietBlocks',0);

for first = 1:agcCfg.blockLen:numel(x)
    n = first:min(first+agcCfg.blockLen-1,numel(x));
    gainDb(n) = state.gainDb;               % chosen from earlier blocks only
    [y(n), clipped] = convert(x(n)*10^(state.gainDb/20), agcCfg);
    if numel(n) == agcCfg.blockLen          % a short last block sets no gain
        state = update_state(state,mean(abs(y(n)).^2),clipped,agcCfg);
    end
end
end

function [y, clipped] = convert(v, c)
% Clip I and Q separately, as the two converters do, and report how many clipped.
re = real(v);
im = imag(v);
clipped = mean([abs(re); abs(im)] >= c.fullScale);
y = v;
if c.saturate
    y = complex(min(max(re,-c.fullScale),c.fullScale), ...
        min(max(im,-c.fullScale),c.fullScale));
end
end

function s = update_state(s, power, clipped, c)
% Decide from one block whether to adapt, and if so update the gain.
if ~isfinite(power)
    return;                                 % NaN or Inf input must not stick
end
outDb = 10*log10(power+c.powerMin);
inDb = outDb-s.gainDb;                      % input level, independent of the gain

% Clipping caps the measured level, so a strong packet after noise can look much
% weaker than it is. A heavily clipped block therefore needs only half the rise.
tooStrong = clipped > c.clipFraction;
attackDb = c.attackDb;
if tooStrong
    attackDb = attackDb/2;
end
if inDb > s.refDb+attackDb                  % much stronger: a packet started
    s.blocksLeft = c.acquireBlocks;
elseif s.blocksLeft == 0                    % frozen: watch for the packet end
    if inDb < s.refDb-c.releaseDb
        s.quietBlocks = s.quietBlocks+1;
    else
        s.quietBlocks = 0;
    end
    % Follow a small rise slowly, so that the peaks of a weak packet's data
    % are compared with that packet's level and not with the noise before it.
    s.refDb = s.refDb+min(max(inDb-s.refDb,0),c.refRiseDb);
    if s.quietBlocks >= c.releaseBlocks
        s.blocksLeft = c.acquireBlocks;
    end
end
if s.blocksLeft == 0
    return;
end

% The error is in dB, so the loop behaves the same at every input level.
errorDb = c.targetDb-outDb;
if tooStrong
    errorDb = min(errorDb,-c.clipStepDb);
end
s.gainDb = limit_gain(s.gainDb+c.loopGain*errorDb,c);
s.refDb = inDb;
s.blocksLeft = s.blocksLeft-1;
s.quietBlocks = 0;
end

function g = limit_gain(g, c)
g = min(max(g,c.minGainDb),c.maxGainDb);
end
