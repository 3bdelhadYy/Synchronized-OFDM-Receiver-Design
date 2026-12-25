function exp_d6(mode, part)
%EXP_D6 Decision D6: zero-forcing or MMSE equalizer.
%   exp_d6(mode,part). SNR at PER 10 % (12 Mbit/s, 100 octets) on flat, medium
%   and long, same packets for both. Deep-fade behaviour is read from the output
%   of equalize_symbols as H goes to zero.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d6',mode,part);
cfg = rx_config();
p = ofdm_params();
exp_check_chain();
opt = struct('methods',{{'zf','mmse'}},'channel',{{'flat','medium','long'}}, ...
    'start',[4 6 6],'step',0.5,'nPackets',600,'mbps',12,'octets',100, ...
    'cfoMaxHz',200e3,'seed',1600,'cfg',cfg);
if ctx.tiny, opt.nPackets = 6; opt.step = 2; end
nc = numel(opt.channel);

snrAt = NaN(2,nc);
est = 0;
for i = 1:nc
    if ~exp_mine(ctx,i), continue; end
    spec = struct('channel',opt.channel{i},'mbps',opt.mbps,'octets',opt.octets, ...
        'cfoMaxHz',opt.cfoMaxHz);
    [v,curve,sec] = exp_snr_at_per(ctx,opt.channel{i},opt, ...
        @(s,n) packet_row(spec,opt,s,opt.seed+i,n,cfg,p),opt.nPackets,opt.start(i),opt.step);
    snrAt(:,i) = v.';
    exp_csv(fullfile(ctx.decisions,['d6_curve_' opt.channel{i} '.csv']),curve,opt);
    est = est+sec*6*600;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

loss = mean(snrAt-min(snrAt,[],1),2);
errScore = exp_scale('D',loss);

% Deep fade: does |X| stay bounded, or at least finite, as |H| -> 0?
peak = zeros(2,1); finite = true(2,1); fade = zeros(2,1);
h = [10.^-(1:12), 0];
for a = 1:2
    for k = 1:numel(h)
        X = equalize_symbols(ones(p.Nfft,1),h(k)*ones(p.Nfft,1),1e-3,opt.methods{a},p);
        peak(a) = max(peak(a),max(abs(X)));
        finite(a) = finite(a) && all(isfinite(X));
    end
    fade(a) = 1+finite(a);
    if finite(a) && peak(a) < 100, fade(a) = 5; end
end
% Real multiplications and divisions per data subcarrier in an 18-symbol packet:
% 4 for Y*W each symbol; once per packet 5 (ZF: |H|^2, W, v) or 6 (MMSE: |H|^2,
% W, g, v).
cost = 4+[5;6]/18;
crit = [exp_crit('snrLossDb',0.50,loss,errScore), ...
    exp_crit('peakOutput',0.25,peak,fade), ...
    exp_crit('opsPerSubcarrier',0.25,cost,exp_scale('B',cost))];
[T,S] = exp_decide('D6',["zf";"mmse"],crit,cost);
for i = 1:nc
    T.(['snrAtPer10_' opt.channel{i}]) = snrAt(:,i);
end
T.packetsPerSnrPoint = repmat(opt.nPackets,2,1);
exp_save_decision(ctx,'d6',T,S,opt);
end

function row = packet_row(spec, opt, snr, seed, n, cfg, p)
spec.snrDb = snr;
[y,info] = exp_packet(spec,seed,n);
base = exp_sync_chain(y,cfg,p);
row = ones(1,numel(opt.methods));
if isempty(base.yFine), return; end
for a = 1:numel(opt.methods)
    cfg.equalizer = opt.methods{a};
    o = exp_outcome(demod_decode(base,cfg,p),info,p);
    row(a) = o.packetError;
end
end
