function [y,truth] = run_channel(x,cfg)
%RUN_CHANNEL Apply multipath, timing, CFO, and AWGN in the documented order.
% Inputs: x (column), optional cfg structure. Outputs: y and truth structure.
x = x(:);
if nargin < 2
    cfg = struct();
end
cfgDefaults.h = 1;
cfgDefaults.nBefore = 0;
cfgDefaults.nAfter = 0;
cfgDefaults.cfoHz = 0;
cfgDefaults.snrDb = Inf;
cfgDefaults.fs = 20e6;
cfgDefaults.stream = [];
names = fieldnames(cfgDefaults);
for i = 1:numel(names)
    name = names{i};
    if ~isfield(cfg,name)
        cfg.(name) = cfgDefaults.(name);
    end
end

mp = apply_multipath(x,cfg.h);
sigPower = mean(abs(mp(1:min(numel(x),numel(mp))).^2));
timed = apply_timing_offset(mp,cfg.nBefore,cfg.nAfter);
cfo = apply_cfo(timed,cfg.cfoHz,cfg.fs);
[y,noiseVar] = apply_awgn(cfo,cfg.snrDb,sigPower,cfg.stream);

truth = struct();
truth.packetStart = cfg.nBefore+1;
truth.ltf1Start = truth.packetStart+192;
truth.signalStart = truth.packetStart+320;
truth.dataStart = truth.packetStart+400;
truth.cfoHz = cfg.cfoHz;
truth.snrDb = cfg.snrDb;
truth.noiseVar = noiseVar;
truth.sigPower = sigPower;
truth.h = cfg.h(:);
end
