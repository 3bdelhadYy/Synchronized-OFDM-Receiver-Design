function exp_d1(mode, part)
%EXP_D1 Decision D1: STF window length L = 16, 32, 64, 128 (docs/DECISIONS.md).
%   exp_d1(mode,part). Threshold and run length at the rx_config defaults.
%   A detection is missed unless its plateau overlaps the true STF. The CFO
%   error uses only the packets that every L detected.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d1',mode,part);
cfg = rx_config();
p = ofdm_params();
opt = struct('L',[16 32 64 128],'snr',[0 3 6 10],'nPackets',5000,'nNoise',20000, ...
    'noiseLen',2000,'octets',100,'cfoMaxHz',200e3,'seed',1100,'cfg',cfg);
if ctx.tiny, opt.nPackets = 20; opt.nNoise = 40; end
na = numel(opt.L);

rows = cell(numel(opt.snr),1);
est = 0;
for i = 1:numel(opt.snr)
    if ~exp_mine(ctx,i), continue; end
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('snr%02d',opt.snr(i)),opt,opt.nPackets, ...
        @(n) packet_row(opt,opt.snr(i),n,cfg,p),500);
    est = est+toc(t)/opt.nPackets*5000;
end
if exp_mine(ctx,numel(opt.snr)+1)
    t = tic;
    noise = exp_trials(ctx,'noise',opt,opt.nNoise,@(n) noise_row(opt,n,cfg,p),1000);
    est = est+toc(t)/opt.nNoise*20000;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

missed = zeros(na,numel(opt.snr));
for i = 1:numel(opt.snr)
    missed(:,i) = 1-mean(rows{i}(:,1:na),1).';
end
r = rows{opt.snr == 10};
err = r(all(r(:,1:na),2),na+1:2*na);
rmsHz = sqrt(mean(err.^2,1)).';
fa = mean(noise,1).';
% Delay line of the lag (16), of the products (L, complex) and of the energies
% (L+16 reals), plus the accumulators P, E1 and E2: complex words.
cost = (16+opt.L+(opt.L+16)/2+2).';

crit = [exp_crit('missed',0.35,mean(missed,2),exp_scale('A',mean(missed,2))), ...
    exp_crit('falseAlarm',0.25,fa,exp_scale('A',fa)), ...
    exp_crit('cfoRmsHz',0.25,rmsHz,exp_scale('C',rmsHz)), ...
    exp_crit('costWords',0.15,cost,exp_scale('B',cost))];
[T,S] = exp_decide('D1',compose('L=%d',opt.L(:)),crit,cost);
for i = 1:numel(opt.snr)
    T.(sprintf('missed%ddB',opt.snr(i))) = missed(:,i);
end
T.falseAlarmUpper95 = exp_upper95(sum(noise,1).',size(noise,1));
T.cfoPackets = repmat(size(err,1),na,1);
T.packetsPerSnr = repmat(opt.nPackets,na,1);
T.noiseRecords = repmat(opt.nNoise,na,1);
exp_save_decision(ctx,'d1',T,S,opt);
end

function row = packet_row(opt, snr, n, cfg, p)
[y,~,truth] = exp_packet(struct('snrDb',snr,'octets',opt.octets, ...
    'cfoMaxHz',opt.cfoMaxHz,'nBefore',[500 500]),opt.seed+snr,n);
na = numel(opt.L);
hit = zeros(1,na); err = NaN(1,na);
for a = 1:na
    cfg.stfL = opt.L(a);
    det = detect_packet(y,cfg,p);
    hit(a) = det.found && det.plateauEnd >= truth.packetStart-cfg.stfL/2 && ...
        det.plateauStart <= truth.packetStart+159;
    if hit(a)
        err(a) = estimate_coarse_cfo(det.P,det.cfoIdx,p)-truth.cfoHz;
    end
end
row = [hit err];
end

function row = noise_row(opt, n, cfg, p)
y = exp_noise(opt.noiseLen,opt.seed+99,n);
row = zeros(1,numel(opt.L));
for a = 1:numel(opt.L)
    cfg.stfL = opt.L(a);
    det = detect_packet(y,cfg,p);
    row(a) = det.found;
end
end
