function exp_d5(mode, part)
%EXP_D5 Decision D5: CP timing off, one symbol, or eight symbols.
%   exp_d5(mode,part). 12 Mbit/s, 100 octets. The timing-error test moves the LTF
%   start given to demod_decode by -3..3 samples (its documented use for this),
%   which is the start CP timing begins from. Each packet is synchronized once.
%   The brief demands CP-based symbol timing, so 'off' is marked rejected.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d5',mode,part);
cfg = rx_config();
p = ofdm_params();
exp_check_chain();
opt = struct('modes',{{'off','first','multi'}},'symbols',[0 1 8], ...
    'channel',{{'flat','flat','flat','short','short','medium','medium','long','long'}}, ...
    'snr',[3 6 10 15 25 15 25 15 25],'nPackets',1000, ...
    'shiftChannel',{{'flat','medium'}},'shiftSnr',[10 15],'shift',-3:3,'nShift',500, ...
    'mbps',12,'octets',100,'cfoMaxHz',200e3,'seed',1500,'cfg',cfg);
if ctx.tiny, opt.nPackets = 4; opt.nShift = 2; end
nc = numel(opt.snr);
ns = numel(opt.shiftSnr);

rows = cell(nc,1);
sh = cell(ns,1);
est = 0;
for i = 1:nc
    if ~exp_mine(ctx,i), continue; end
    spec = struct('channel',opt.channel{i},'snrDb',opt.snr(i),'mbps',opt.mbps, ...
        'octets',opt.octets,'cfoMaxHz',opt.cfoMaxHz);
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('%s%02d',opt.channel{i},opt.snr(i)),opt,opt.nPackets, ...
        @(n) packet_row(spec,opt,opt.seed+i,n,cfg,p,0),100);
    est = est+toc(t)/opt.nPackets*1000;
end
for i = 1:ns
    if ~exp_mine(ctx,nc+i), continue; end
    spec = struct('channel',opt.shiftChannel{i},'snrDb',opt.shiftSnr(i),'mbps',opt.mbps, ...
        'octets',opt.octets,'cfoMaxHz',opt.cfoMaxHz);
    t = tic;
    sh{i} = exp_trials(ctx,sprintf('shift_%s%02d',opt.shiftChannel{i},opt.shiftSnr(i)),opt, ...
        opt.nShift,@(n) packet_row(spec,opt,opt.seed+20+i,n,cfg,p,opt.shift),100);
    est = est+toc(t)/opt.nShift*500;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

per = zeros(3,nc);
for i = 1:nc
    per(:,i) = mean(rows{i},1).';
end
% shift rows hold the three modes for shift 1, then for shift 2, ...
perShift = zeros(3,numel(opt.shift));
for i = 1:ns
    perShift = perShift+reshape(mean(sh{i},1),3,[])/ns;
end
awgn = mean(per(:,strcmp(opt.channel,'flat')),2);
multi = mean(per(:,~strcmp(opt.channel,'flat')),2);
recovery = mean(perShift,2);
cost = opt.symbols(:);
costScore = 5*(cost == 0)+3*(cost == 1)+2*(cost == 8);
crit = [exp_crit('awgnPer',0.30,awgn,exp_scale('A',awgn)), ...
    exp_crit('multipathPer',0.30,multi,exp_scale('A',multi)), ...
    exp_crit('shiftPer',0.20,recovery,exp_scale('A',recovery)), ...
    exp_crit('costSymbols',0.20,cost,costScore)];
[T,S] = exp_decide('D5',string(opt.modes(:)),crit,cost,[true;false;false], ...
    ["no CP-based timing (brief chain step 5)";"";""]);
for i = 1:nc
    T.(sprintf('per_%s%ddB',opt.channel{i},opt.snr(i))) = per(:,i);
end
for i = 1:numel(opt.shift)
    sign = 'p';
    if opt.shift(i) < 0, sign = 'm'; end
    T.(sprintf('per_shift_%s%d',sign,abs(opt.shift(i)))) = perShift(:,i);
end
T.packetsPerCondition = repmat(opt.nPackets,3,1);
T.packetsPerShift = repmat(opt.nShift,3,1);
exp_save_decision(ctx,'d5',T,S,opt);
end

function row = packet_row(spec, opt, seed, n, cfg, p, shifts)
% Packet error of each CP mode (columns) for each shift of the LTF start.
[y,info] = exp_packet(spec,seed,n);
base = exp_sync_chain(y,cfg,p);
row = ones(numel(opt.modes),numel(shifts));
if ~isempty(base.yFine)
    for j = 1:numel(shifts)
        for a = 1:numel(opt.modes)
            res = base;
            res.ltf.ltf1Start = res.ltf.ltf1Start+shifts(j);
            cfg.cpMode = opt.modes{a};
            o = exp_outcome(demod_decode(res,cfg,p),info,p);
            row(a,j) = o.packetError;
        end
    end
end
row = row(:).';
end
