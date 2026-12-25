function exp_d4(mode, part)
%EXP_D4 Decision D4: LTF timing by single peak, pair 64 apart, or first path.
%   exp_d4(mode,part). Failure: the estimate error e is outside
%   backoff-16+(Lh-1) <= e <= backoff. Same coarse-corrected samples for all
%   three; packets that were not detected are left out.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d4',mode,part);
cfg = rx_config();
p = ofdm_params();
exp_check_chain();
opt = struct('methods',{{'single','pair','firstpath'}}, ...
    'channel',{{'flat','flat','flat','short','short','medium','medium','long','long'}}, ...
    'snr',[0 5 10 10 20 10 20 10 20],'nPackets',3000,'octets',100,'cfoMaxHz',200e3, ...
    'seed',1400,'cfg',cfg);
if ctx.tiny, opt.nPackets = 10; end
nc = numel(opt.snr);

rows = cell(nc,1);
est = 0;
for i = 1:nc
    if ~exp_mine(ctx,i), continue; end
    spec = struct('channel',opt.channel{i},'snrDb',opt.snr(i),'octets',opt.octets, ...
        'cfoMaxHz',opt.cfoMaxHz);
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('%s%02d',opt.channel{i},opt.snr(i)),opt,opt.nPackets, ...
        @(n) packet_row(spec,opt,opt.seed+i,n,cfg,p),250);
    est = est+toc(t)/opt.nPackets*3000;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

fail = zeros(3,nc); used = zeros(1,nc);
for i = 1:nc
    r = rows{i}(~any(isnan(rows{i}),2),:);
    used(i) = size(r,1);
    fail(:,i) = mean(r,1).';
end
awgn = mean(fail(:,strcmp(opt.channel,'flat')),2);
multi = mean(fail(:,~strcmp(opt.channel,'flat')),2);
% Per input sample: 64-tap complex correlator (256 real multiplications), |c|^2
% and the division by the energy (3), 64 stored samples. 'pair' adds 64 stored
% metrics (32 complex words); 'firstpath' adds the ratio product and 16 more.
cost = [256+3+64; 256+3+64+32; 256+3+1+64+32+8];
crit = [exp_crit('awgnFailures',0.35,awgn,exp_scale('A',awgn)), ...
    exp_crit('multipathFailures',0.45,multi,exp_scale('A',multi)), ...
    exp_crit('cost',0.20,cost,exp_scale('B',cost))];
[T,S] = exp_decide('D4',string(opt.methods(:)),crit,cost);
for i = 1:nc
    T.(sprintf('fail_%s%ddB',opt.channel{i},opt.snr(i))) = fail(:,i);
end
T.minPacketsPerCondition = repmat(min(used),3,1);
exp_save_decision(ctx,'d4',T,S,opt);
end

function row = packet_row(spec, opt, seed, n, cfg, p)
[y,~,truth] = exp_packet(spec,seed,n);
row = NaN(1,numel(opt.methods));
det = detect_packet(y,cfg,p);
if ~det.found, return; end
yc = correct_cfo(y,estimate_coarse_cfo(det.P,det.cfoIdx,p),p.fs);
Lh = numel(truth.h);
for a = 1:numel(opt.methods)
    cfg.ltfMethod = opt.methods{a};
    t = ltf_timing(yc,[det.plateauStart+64, det.plateauEnd+192],cfg,p);
    if isempty(t.ltf1Start)
        row(a) = 1;
    else
        e = t.ltf1Start-truth.ltf1Start;
        row(a) = ~(e >= cfg.backoff-p.Ncp+Lh-1 && e <= cfg.backoff);
    end
end
end
