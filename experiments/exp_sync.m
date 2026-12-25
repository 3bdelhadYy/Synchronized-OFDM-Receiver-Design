function exp_sync(mode, part)
%EXP_SYNC Synchronization statistics of the default settings against SNR.
%   exp_sync(mode,part): detection and false detections, false alarms on noise,
%   coarse and total CFO error with theory, LTF timing errors on four channels,
%   CP timing offsets, and the behaviour of the coarse estimator over its range.
%   Writes stf_detection, stf_false_alarm, coarse_cfo, ltf_timing, fine_cfo and
%   cp_timing (CSV) and the sync_*.pdf and cfo_estimate_vs_true.pdf figures.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('sync',mode,part);
cfg = rx_config();
p = ofdm_params();
exp_check_chain();
opt = struct('snr',[-4 -2 0 1 2 3 4 6 8 10 15 20 30],'nDet',1000, ...
    'channels',{{'flat','short','medium','long'}},'chanSnr',[0 5 10 20], ...
    'nLtf',1000,'nCp',1000,'nNoise',20000,'noiseLen',2000,'octets',100, ...
    'cfoMaxHz',200e3,'rangeCfoKHz',[0 100 -100 300 -300 600 -600 620 700 -700], ...
    'rangeSnr',[5 10 20],'nRange',500,'sweepKHz',-900:25:900,'nSweep',20, ...
    'seed',5100,'cfg',cfg);
if ctx.tiny
    opt.nDet = 10; opt.nLtf = 10; opt.nCp = 10; opt.nNoise = 40; opt.nRange = 5; opt.nSweep = 2;
end
full = struct('nDet',1000,'nLtf',1000,'nCp',1000,'nNoise',20000,'nRange',500,'nSweep',20);
est = 0;
unit = 0;

% 1. Detection and CFO on the flat channel.
det = cell(numel(opt.snr),1);
for i = 1:numel(opt.snr)
    unit = unit+1; if ~exp_mine(ctx,unit), continue; end
    t = tic;
    det{i} = exp_trials(ctx,sprintf('det_%+05.1f',opt.snr(i)),opt,opt.nDet, ...
        @(n) det_row(opt,opt.snr(i),n,cfg,p),250);
    est = est+toc(t)/opt.nDet*full.nDet;
end
% 2. Noise only.
unit = unit+1;
if exp_mine(ctx,unit)
    t = tic;
    noise = exp_trials(ctx,'noise',opt,opt.nNoise, ...
        @(n) double(detect_packet(exp_noise(opt.noiseLen,opt.seed+1,n),cfg,p).found),1000);
    est = est+toc(t)/opt.nNoise*full.nNoise;
end
% 3. LTF and CP timing on flat and multipath.
ltf = cell(numel(opt.channels),numel(opt.chanSnr));
cp = ltf;
for c = 1:numel(opt.channels)
    for s = 1:numel(opt.chanSnr)
        unit = unit+1; if ~exp_mine(ctx,unit), continue; end
        key = sprintf('%s_%+05.1f',opt.channels{c},opt.chanSnr(s));
        spec = struct('channel',opt.channels{c},'snrDb',opt.chanSnr(s), ...
            'octets',opt.octets,'cfoMaxHz',opt.cfoMaxHz);
        t = tic;
        ltf{c,s} = exp_trials(ctx,['ltf_' key],opt,opt.nLtf,@(n) ltf_row(spec,opt.seed+2,n,cfg,p),250);
        cp{c,s} = exp_trials(ctx,['cp_' key],opt,opt.nCp,@(n) cp_row(spec,opt.seed+3,n,cfg,p),250);
        est = est+toc(t)/opt.nLtf*full.nLtf;
    end
end
% 4. Coarse estimator over and beyond its range.
range = cell(numel(opt.rangeCfoKHz),numel(opt.rangeSnr));
for i = 1:numel(opt.rangeCfoKHz)
    for s = 1:numel(opt.rangeSnr)
        unit = unit+1; if ~exp_mine(ctx,unit), continue; end
        spec = struct('snrDb',opt.rangeSnr(s),'octets',opt.octets,'cfoHz',1e3*opt.rangeCfoKHz(i));
        t = tic;
        range{i,s} = exp_trials(ctx,sprintf('range_%+05d_%+05.1f',opt.rangeCfoKHz(i),opt.rangeSnr(s)), ...
            opt,opt.nRange,@(n) coarse_row(spec,opt.seed+4,n,cfg,p),250);
        est = est+toc(t)/opt.nRange*full.nRange;
    end
end
sweep = cell(numel(opt.sweepKHz),1);
for i = 1:numel(opt.sweepKHz)
    unit = unit+1; if ~exp_mine(ctx,unit), continue; end
    spec = struct('snrDb',20,'octets',opt.octets,'cfoHz',1e3*opt.sweepKHz(i));
    t = tic;
    sweep{i} = exp_trials(ctx,sprintf('sweep_%+05d',opt.sweepKHz(i)),opt,opt.nSweep, ...
        @(n) coarse_row(spec,opt.seed+5,n,cfg,p),100);
    est = est+toc(t)/opt.nSweep*full.nSweep;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

% ---- tables ----
ns = numel(opt.snr);
D = zeros(ns,14);
for i = 1:ns
    r = det{i};            % [found hit errCoarse errTotal]
    n = size(r,1);
    missed = sum(~r(:,2));
    wrong = sum(r(:,1) & ~r(:,2));
    ok = r(:,2) == 1 & ~isnan(r(:,4));
    rho = 10^(opt.snr(i)/10);
    res = r(ok,3);
    D(i,:) = [opt.snr(i), n, missed, missed/n, exp_upper95(missed,n), wrong, ...
        nnz(ok), rmsv(r(ok,3)), rmsv(r(ok,4)), ...
        p.fs/(2*pi*16)*sqrt(16/(cfg.stfL^2*rho)), p.fs/(2*pi*64)*sqrt(1/(64*rho)), ...
        maxabs(res), mean(r(:,2)), mean(r(:,3),'omitnan')];
end
names = {'snrDb','packets','missed','missedRate','missedUpper95','falseDetections', ...
    'cfoTrials','rmsCoarseHz','rmsTotalHz','theoryCoarseOneWindowHz','theoryFineHz', ...
    'maxResidualAfterCoarseHz','detectionProbability','meanCoarseErrorHz'};
D = array2table(D,'VariableNames',names);
exp_write(ctx.out,'stf_detection',D(:,[1:6 13]),opt);
exp_write(ctx.out,'fine_cfo',D(:,[1 7 8 9 11 12]),opt);

fa = sum(noise);
F = table(numel(noise),opt.noiseLen,fa,fa/numel(noise),exp_upper95(fa,numel(noise)), ...
    'VariableNames',{'records','samplesPerRecord','falseAlarms','rate','upper95'});
exp_write(ctx.out,'stf_false_alarm',F,opt);

L = table(); C = table();
for c = 1:numel(opt.channels)
    Lh = numel(channel_profiles(opt.channels{c}));
    early = cfg.backoff-p.Ncp+Lh-1;
    valid = valid_fft_backoff(Lh,p);
    for s = 1:numel(opt.chanSnr)
        e = ltf{c,s}; e = e(~isnan(e));
        in = e >= early & e <= cfg.backoff;
        L = [L; table(string(opt.channels{c}),opt.chanSnr(s),numel(e),mean(e == 0), ...
            mean(in),sum(~in),exp_upper95(sum(~in),numel(e)),rmsv(e),min([e; NaN]),max([e; NaN]), ...
            'VariableNames',{'channel','snrDb','trials','exact','insideWindow', ...
            'failures','failureUpper95','rmsSamples','minError','maxError'})]; %#ok<AGROW>
        o = cp{c,s};
        C = [C; table(string(opt.channels{c}),opt.chanSnr(s),size(o,1), ...
            mean(o(:,1) == 0),rmsv(o(:,1)),mean(o(:,2) == 0),rmsv(o(:,2)), ...
            string(sprintf('%d..%d',min(valid),max(valid))), ...
            'VariableNames',{'channel','snrDb','trials','exact1','rms1','exact8', ...
            'rms8','validBackoff'})]; %#ok<AGROW>
    end
end
exp_write(ctx.out,'ltf_timing',L,opt);
exp_write(ctx.out,'cp_timing',C,opt);

R = table();
for i = 1:numel(opt.rangeCfoKHz)
    for s = 1:numel(opt.rangeSnr)
        r = range{i,s}; est1 = r(~isnan(r));
        truth = 1e3*opt.rangeCfoKHz(i);
        wrapped = mod(truth+625e3,1.25e6)-625e3;
        R = [R; table(opt.rangeCfoKHz(i),opt.rangeSnr(s),numel(est1),mean(est1)/1e3, ...
            rmsv(est1-truth)/1e3,wrapped/1e3,mean(abs(est1-wrapped) > 312.5e3), ...
            p.fs/(2*pi*16)*sqrt(16/(cfg.stfL^2*10^(opt.rangeSnr(s)/10)))/1e3, ...
            'VariableNames',{'trueKHz','snrDb','trials','meanEstimateKHz','rmsErrorKHz', ...
            'expectedKHz','wrappedAwayFraction','theoryOneWindowKHz'})]; %#ok<AGROW>
    end
end
exp_write(ctx.out,'coarse_cfo',R,opt);

% ---- figures ----
f = exp_fig(14,8); ax = axes(f);
plot(ax,D.snrDb,D.detectionProbability,'-o');
xlabel(ax,'SNR (dB)'); ylabel(ax,'Detection probability'); ylim(ax,[0 1.05]);
exp_export(f,ctx,'sync_detection.pdf');

f = exp_fig(14,9); ax = axes(f); ax.YScale = 'log';
plot(ax,D.snrDb,D.rmsCoarseHz,'o-');
plot(ax,D.snrDb,D.rmsTotalHz,'s-');
plot(ax,D.snrDb,D.theoryCoarseOneWindowHz,'--');
plot(ax,D.snrDb,D.theoryFineHz,':','LineWidth',1.4);
xlabel(ax,'SNR (dB)'); ylabel(ax,'RMS CFO error (Hz)');
legend(ax,{'coarse, measured','coarse + fine, measured','coarse theory (one window)', ...
    'fine theory'},'Location','northeast');
exp_export(f,ctx,'sync_cfo_rmse.pdf');

f = exp_fig(14,9); ax = axes(f); ax.YScale = 'log';
h = gobjects(1,numel(opt.channels));
for c = 1:numel(opt.channels)
    t = L(L.channel == opt.channels{c},:);
    y = 1-t.insideWindow; y(y == 0) = NaN;
    h(c) = plot(ax,t.snrDb,y,exp_style(c));
    z = t.failures == 0;
    plot(ax,t.snrDb(z),t.failureUpper95(z),'v','MarkerFaceColor','w','MarkerSize',3+c);
end
xlabel(ax,'SNR (dB)'); ylabel(ax,'LTF timing failure rate');
h(end+1) = plot(ax,NaN,NaN,'v','MarkerFaceColor','w');
legend(ax,h,[opt.channels, {'95 % upper bound (none seen)'}],'Location','northeast');
exp_export(f,ctx,'sync_timing.pdf');

f = exp_fig(14,8); ax = axes(f);
m = cellfun(@(r) median(r,'omitnan'),sweep)/1e3;
plot(ax,opt.sweepKHz,m,'o');
plot(ax,opt.sweepKHz,opt.sweepKHz,':');
xline(ax,[-625 625],'--');
xlabel(ax,'True CFO (kHz)'); ylabel(ax,'Coarse estimate, median (kHz)');
ylim(ax,[-750 750]);
legend(ax,{'estimate, 20 dB','estimate = true','\pm625 kHz'},'Location','northwest');
exp_export(f,ctx,'cfo_estimate_vs_true.pdf');
end

function row = det_row(opt, snr, n, cfg, p)
[y,~,truth] = exp_packet(struct('snrDb',snr,'octets',opt.octets, ...
    'cfoMaxHz',opt.cfoMaxHz,'nBefore',[500 500]),opt.seed,n);
res = exp_sync_chain(y,cfg,p);
found = res.det.found;
hit = found && res.det.plateauEnd >= truth.packetStart-cfg.stfL/2 && ...
    res.det.plateauStart <= truth.packetStart+159;
coarse = NaN; total = NaN;
if found
    coarse = res.cfoCoarse-truth.cfoHz;
    if ~isempty(res.cfoTotal), total = res.cfoTotal-truth.cfoHz; end
end
row = [found hit coarse total];
end

function e = ltf_row(spec, seed, n, cfg, p)
% LTF timing error in samples; NaN if the packet was not detected.
[y,~,truth] = exp_packet(spec,seed,n);
res = exp_sync_chain(y,cfg,p);
e = NaN;
if res.det.found && ~isempty(res.ltf) && ~isempty(res.ltf.ltf1Start)
    e = res.ltf.ltf1Start-truth.ltf1Start;
end
end

function row = cp_row(spec, seed, n, cfg, p)
% CP timing offset alone, from the true SIGNAL start, one and eight symbols.
[y,~,truth] = exp_packet(spec,seed,n);
y = correct_cfo(y,truth.cfoHz,p.fs);
a = cp_timing(y,truth.signalStart,1,cfg,p);
b = cp_timing(y,truth.signalStart,8,cfg,p);
row = [a.offset b.offset];
end

function est = coarse_row(spec, seed, n, cfg, p)
y = exp_packet(spec,seed,n);
det = detect_packet(y,cfg,p);
est = NaN;
if det.found, est = estimate_coarse_cfo(det.P,det.cfoIdx,p); end
end

function v = rmsv(x)
v = sqrt(mean(x.^2));
end

function v = maxabs(x)
v = max([abs(x(:)); NaN]);
end
