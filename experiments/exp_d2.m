function exp_d2(mode, part)
%EXP_D2 Decision D2: detection threshold and run length (docs/DECISIONS.md).
%   exp_d2(mode,part). L = 64. All 15 combinations see the same packets and noise
%   records. The arithmetic cost is the same for all, so a tie goes to the
%   shorter run (less latency) and then to the higher total.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d2',mode,part);
cfg = rx_config();
p = ofdm_params();
opt = struct('threshold',[0.2 0.3 0.4 0.5 0.6],'minRun',[16 32 48], ...
    'channel',{{'flat','flat','flat','flat','medium','medium','long','long'}}, ...
    'snr',[0 3 6 10 6 10 6 10],'nPackets',2000,'nNoise',20000,'noiseLen',2000, ...
    'octets',100,'cfoMaxHz',200e3,'seed',1200,'cfg',cfg);
if ctx.tiny, opt.nPackets = 10; opt.nNoise = 40; end
[thr,run] = ndgrid(opt.threshold,opt.minRun);
thr = thr(:); run = run(:);
nc = numel(opt.snr);

rows = cell(nc,1);
est = 0;
for i = 1:nc
    if ~exp_mine(ctx,i), continue; end
    spec = struct('channel',opt.channel{i},'snrDb',opt.snr(i),'octets',opt.octets, ...
        'cfoMaxHz',opt.cfoMaxHz,'nBefore',[500 500]);
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('%s%02d',opt.channel{i},opt.snr(i)),opt,opt.nPackets, ...
        @(n) packet_row(spec,opt.seed+i,n,cfg,p,thr,run),500);
    est = est+toc(t)/opt.nPackets*2000;
end
if exp_mine(ctx,nc+1)
    t = tic;
    noise = exp_trials(ctx,'noise',opt,opt.nNoise,@(n) detect_all( ...
        exp_noise(opt.noiseLen,opt.seed+99,n),cfg,p,thr,run),1000);
    est = est+toc(t)/opt.nNoise*20000;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

missed = zeros(numel(thr),nc);
for i = 1:nc
    missed(:,i) = 1-mean(rows{i},1).';
end
awgn = mean(missed(:,strcmp(opt.channel,'flat')),2);
multi = mean(missed(:,~strcmp(opt.channel,'flat')),2);
fa = mean(noise,1).';
crit = [exp_crit('missed',0.40,awgn,exp_scale('A',awgn)), ...
    exp_crit('falseAlarm',0.40,fa,exp_scale('A',fa)), ...
    exp_crit('multipathMissed',0.20,multi,exp_scale('A',multi))];
alt = compose('thr=%.1f run=%d',thr,run);
[T,S] = exp_decide('D2',alt,crit,run);
for i = 1:nc
    T.(sprintf('missed_%s%ddB',opt.channel{i},opt.snr(i))) = missed(:,i);
end
T.falseAlarmUpper95 = exp_upper95(sum(noise,1).',size(noise,1));
T.packetsPerCondition = repmat(opt.nPackets,numel(thr),1);
T.noiseRecords = repmat(opt.nNoise,numel(thr),1);
exp_save_decision(ctx,'d2',T,S,opt);
end

function row = packet_row(spec, seed, n, cfg, p, thr, run)
[y,~,truth] = exp_packet(spec,seed,n);
[found,first,last] = detect_all(y,cfg,p,thr,run);
row = found & last >= truth.packetStart-cfg.stfL/2 & first <= truth.packetStart+159;
end

function [found, first, last] = detect_all(y, cfg, p, thr, run)
n = numel(thr);
found = false(1,n); first = NaN(1,n); last = NaN(1,n);
for a = 1:n
    cfg.stfThreshold = thr(a);
    cfg.stfMinRun = run(a);
    det = detect_packet(y,cfg,p);
    if det.found
        found(a) = true; first(a) = det.plateauStart; last(a) = det.plateauEnd;
    end
end
found = double(found);
end
