function exp_d3(mode, part)
%EXP_D3 Decision D3: coarse only, fine only, or coarse then fine CFO.
%   exp_d3(mode,part). RMS error at 10 and 20 dB (CFO within 100 kHz, pooled),
%   capture range measured at 20 dB, cost in real multiplications per packet.
%   The brief demands both a coarse and a fine stage, so the single-stage
%   methods are marked as rejected; their totals are still reported.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d3',mode,part);
cfg = rx_config();
p = ofdm_params();
exp_check_chain();
opt = struct('snr',[10 20],'nPackets',5000,'cfoMaxHz',100e3, ...
    'captureHz',1e3*[-600 -400 -233 -150 150 233 400 600],'nCapture',200, ...
    'captureTolHz',10e3,'octets',100,'seed',1300,'cfg',cfg);
if ctx.tiny, opt.nPackets = 20; opt.nCapture = 3; end

rows = cell(numel(opt.snr),1);
cap = cell(numel(opt.captureHz),1);
est = 0;
for i = 1:numel(opt.snr)
    if ~exp_mine(ctx,i), continue; end
    spec = struct('snrDb',opt.snr(i),'octets',opt.octets,'cfoMaxHz',opt.cfoMaxHz);
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('snr%02d',opt.snr(i)),opt,opt.nPackets, ...
        @(n) methods_row(spec,opt.seed+i,n,cfg,p),500);
    est = est+toc(t)/opt.nPackets*5000;
end
for i = 1:numel(opt.captureHz)
    if ~exp_mine(ctx,numel(opt.snr)+i), continue; end
    spec = struct('snrDb',20,'octets',opt.octets,'cfoHz',opt.captureHz(i));
    t = tic;
    cap{i} = exp_trials(ctx,sprintf('cap%+04d',opt.captureHz(i)/1e3),opt,opt.nCapture, ...
        @(n) methods_row(spec,opt.seed+10,n,cfg,p),100);
    est = est+toc(t)/opt.nCapture*200;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

perSnr = zeros(3,numel(opt.snr));
all20 = [];
for i = 1:numel(opt.snr)
    r = rows{i}(~any(isnan(rows{i}),2),:);
    perSnr(:,i) = sqrt(mean(r.^2,1)).';
    all20 = [all20; r]; %#ok<AGROW>
end
rmsHz = sqrt(mean(all20.^2,1)).';

% Captured: at least 99 % of packets within the tolerance at that offset.
ok = zeros(3,numel(opt.captureHz));
for i = 1:numel(opt.captureHz)
    ok(:,i) = mean(abs(cap{i}) <= opt.captureTolHz,1).' >= 0.99;
end
captured = zeros(3,1); range = zeros(3,1);
for a = 1:3
    edges = sort(unique(abs(opt.captureHz)));
    good = arrayfun(@(f) all(ok(a,abs(opt.captureHz) <= f)),edges);
    captured(a) = max([0 edges(good)]);
    range(a) = 1+2*(captured(a) >= 233e3);
    if captured(a) >= 600e3, range(a) = 5; end
end
% Real multiplications for a 100-octet, 12 Mbit/s packet: 4 per corrected
% sample, 4 per product of the fine correlation; the coarse angle reuses the
% detector's correlation. receiver.m corrects the buffer once per stage.
nSamples = numel(tx_packet(zeros(800,1),12));
cost = [4*nSamples; 4*nSamples+4*p.Nfft; 8*nSamples+4*p.Nfft];

crit = [exp_crit('rmsHz',0.40,rmsHz,exp_scale('C',rmsHz)), ...
    exp_crit('capturedHz',0.40,captured,range), ...
    exp_crit('costMults',0.20,cost,exp_scale('B',cost))];
reason = ["no fine stage (brief task 4)"; "no coarse stage (brief task 2)"; ""];
[T,S] = exp_decide('D3',["coarse only";"fine only";"coarse then fine"],crit,cost, ...
    [true;true;false],reason);
for i = 1:numel(opt.snr)
    T.(sprintf('rmsHz_%ddB',opt.snr(i))) = perSnr(:,i);
end
T.packets = repmat(size(all20,1),3,1);
exp_save_decision(ctx,'d3',T,S,opt);
end

function row = methods_row(spec, seed, n, cfg, p)
% CFO error of coarse only, fine only and both; NaN if a method has no estimate.
[y,~,truth] = exp_packet(spec,seed,n);
row = NaN(1,3);
res = exp_sync_chain(y,cfg,p);
if ~res.det.found, return; end
row(1) = res.cfoCoarse-truth.cfoHz;
if ~isempty(res.cfoTotal), row(3) = res.cfoTotal-truth.cfoHz; end
% Fine only: LTF timing and the fine estimate on the uncorrected samples.
t = ltf_timing(y,[res.det.plateauStart+64, res.det.plateauEnd+192],cfg,p);
if ~isempty(t.ltf1Start)
    row(2) = estimate_fine_cfo(y,t.ltf1Start,p)-truth.cfoHz;
end
end
