function exp_s2(mode, part)
%EXP_S2 Supplementary check S2: window length, threshold and run length together.
%   exp_s2(mode,part). L = 32, 64; threshold 0.2, 0.3; run 16, 32. D2 weights;
%   missed = mean over flat 0, 3, 6 dB, multipath = medium 6 dB. Rejected if the
%   95 % upper bound of the false alarms per 2000-sample record exceeds 1e-3.
%   Tie (0.25): lower coarse CFO error (RMS at flat 6 dB over the packets every
%   alternative detected). Also the longest run above threshold seen in noise,
%   and the PER of the complete receiver at 6 Mbit/s, 0 to 4 dB.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('s2',mode,part);
cfg = rx_config();
p = ofdm_params();
opt = struct('L',[32 64],'threshold',[0.2 0.3],'minRun',[16 32], ...
    'channel',{{'flat','flat','flat','medium'}},'snr',[0 3 6 6],'nPackets',5000, ...
    'nNoise',100000,'noiseLen',2000,'octets',100,'cfoMaxHz',200e3, ...
    'perSnr',0:4,'nPer',1000,'perMbps',6,'seed',2000,'cfg',cfg);
if ctx.tiny, opt.nPackets = 6; opt.nNoise = 60; opt.nPer = 3; end
[L,thr,run] = ndgrid(opt.L,opt.threshold,opt.minRun);
alts = [L(:) thr(:) run(:)];
na = size(alts,1);
nc = numel(opt.snr);

rows = cell(nc,1);
per = cell(numel(opt.perSnr),1);
unit = 0; est = 0;
for i = 1:nc
    unit = unit+1; if ~exp_mine(ctx,unit), continue; end
    spec = struct('channel',opt.channel{i},'snrDb',opt.snr(i),'octets',opt.octets, ...
        'cfoMaxHz',opt.cfoMaxHz,'nBefore',[500 500]);
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('%s%02d',opt.channel{i},opt.snr(i)),opt,opt.nPackets, ...
        @(n) packet_row(spec,opt.seed+i,n,cfg,p,alts),500);
    est = est+toc(t)/opt.nPackets*5000;
end
unit = unit+1;
if exp_mine(ctx,unit)
    exp_check_runs(opt,cfg,p,alts);
    t = tic;
    noise = exp_trials(ctx,'noise',opt,opt.nNoise,@(n) noise_row(opt,n),5000);
    est = est+toc(t)/opt.nNoise*100000;
end
for i = 1:numel(opt.perSnr)
    unit = unit+1; if ~exp_mine(ctx,unit), continue; end
    spec = struct('snrDb',opt.perSnr(i),'mbps',opt.perMbps,'octets',opt.octets, ...
        'cfoMaxHz',opt.cfoMaxHz);
    t = tic;
    per{i} = exp_trials(ctx,sprintf('per%02d',opt.perSnr(i)),opt,opt.nPer, ...
        @(n) per_row(spec,opt.seed+20+i,n,cfg,p,alts),100);
    est = est+toc(t)/opt.nPer*1000;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

missed = zeros(na,nc);
for i = 1:nc
    missed(:,i) = 1-mean(rows{i}(:,1:na),1).';
end
flat = strcmp(opt.channel,'flat');
r = rows{find(flat & opt.snr == 6,1)};
err = r(all(r(:,1:na),2),na+1:2*na);
rmsHz = sqrt(mean(err.^2,1)).';
% noise rows: longest run for (L, threshold) in the order of runKeys.
[runL,runThr] = ndgrid(opt.L,opt.threshold);
fa = zeros(na,1); longest = zeros(na,1); falseCount = zeros(na,1);
for a = 1:na
    k = find(runL(:) == alts(a,1) & runThr(:) == alts(a,2));
    longest(a) = max(noise(:,k));
    falseCount(a) = sum(noise(:,k) >= alts(a,3));
    fa(a) = falseCount(a)/size(noise,1);
end
upper = exp_upper95(falseCount,size(noise,1));
rejected = upper > 1e-3 & ~ctx.tiny;     % 60 trial records cannot bound 1e-3
reason = strings(na,1);
reason(rejected) = "false-alarm upper bound above 1e-3 per record";
awgn = mean(missed(:,flat),2);
multi = mean(missed(:,~flat),2);
crit = [exp_crit('missed',0.40,awgn,exp_scale('A',awgn)), ...
    exp_crit('falseAlarm',0.40,fa,exp_scale('A',fa)), ...
    exp_crit('multipathMissed',0.20,multi,exp_scale('A',multi))];
alt = compose('L=%d thr=%.1f run=%d',alts);
[T,S] = exp_decide('S2',alt,crit,rmsHz,rejected,reason);
T.coarseRmsHz = rmsHz;
T.falseAlarms = falseCount;
T.falseAlarmUpper95 = upper;
T.longestNoiseRun = longest;
for i = 1:nc
    T.(sprintf('missed_%s%ddB',opt.channel{i},opt.snr(i))) = missed(:,i);
end
P = zeros(na,numel(opt.perSnr));
for i = 1:numel(opt.perSnr)
    P(:,i) = mean(per{i},1).';
    T.(sprintf('per6M_%ddB',opt.perSnr(i))) = P(:,i);
end
T.packetsPerCondition = repmat(opt.nPackets,na,1);
T.cfoPackets = repmat(size(err,1),na,1);
T.noiseRecords = repmat(size(noise,1),na,1);
T.packetsPerPerPoint = repmat(opt.nPer,na,1);
exp_save_decision(ctx,'s2',T,S,opt);
end

function row = packet_row(spec, seed, n, cfg, p, alts)
% [hit of each alternative, coarse CFO error of each (NaN if missed)]
[y,~,truth] = exp_packet(spec,seed,n);
na = size(alts,1);
hit = zeros(1,na); err = NaN(1,na);
for a = 1:na
    c = settings_of(cfg,alts(a,:));
    det = detect_packet(y,c,p);
    hit(a) = det.found && det.plateauEnd >= truth.packetStart-c.stfL/2 && ...
        det.plateauStart <= truth.packetStart+159;
    if hit(a)
        err(a) = estimate_coarse_cfo(det.P,det.cfoIdx,p)-truth.cfoHz;
    end
end
row = [hit err];
end

function row = noise_row(opt, n)
% Longest run of M >= threshold in one noise record, per (L, threshold).
y = exp_noise(opt.noiseLen,opt.seed+99,n);
row = zeros(1,numel(opt.L)*numel(opt.threshold));
for i = 1:numel(opt.L)
    [~,M] = stf_metric(y,opt.L(i),16);
    for j = 1:numel(opt.threshold)
        edges = diff([0; M >= opt.threshold(j); 0]);
        len = find(edges == -1)-find(edges == 1);
        row(i+(j-1)*numel(opt.L)) = max([len; 0]);
    end
end
end

function exp_check_runs(opt, cfg, p, alts)
% The run length criterion used on noise must be the one of detect_packet.
[runL,runThr] = ndgrid(opt.L,opt.threshold);
for n = 1:20
    y = exp_packet(struct('snrDb',mod(n,5)),opt.seed+98,n);
    for a = 1:size(alts,1)
        c = settings_of(cfg,alts(a,:));
        det = detect_packet(y,c,p);
        [~,M] = stf_metric(y,c.stfL,16);
        edges = diff([0; M >= c.stfThreshold; 0]);
        len = find(edges == -1)-find(edges == 1);
        assert(det.found == any(len >= c.stfMinRun),'exp:s2','Run rule differs.');
    end
end
assert(numel(runL) == numel(runThr));
end

function row = per_row(spec, seed, n, cfg, p, alts)
% Packet error of the complete receiver for each alternative.
[y,info] = exp_packet(spec,seed,n);
row = zeros(1,size(alts,1));
for a = 1:size(alts,1)
    o = exp_outcome(receiver(y,settings_of(cfg,alts(a,:)),p),info,p);
    row(a) = o.packetError;
end
end

function cfg = settings_of(cfg, alt)
cfg.stfL = alt(1);
cfg.stfThreshold = alt(2);
cfg.stfMinRun = alt(3);
end
