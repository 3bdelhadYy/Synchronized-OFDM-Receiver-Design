function exp_s1(mode, part)
%EXP_S1 Supplementary check S1: the D8 comparison again at 54 Mbit/s.
%   exp_s1(mode,part). Flat, 100 octets, SNR at PER 10 %, same packets for all.
%   The D8 table is scored again with the larger SNR loss of 12 and 54 Mbit/s;
%   its other measurements are read from results/decisions/d8.mat. Written to
%   s1.csv; d8.csv stays as it was. See docs/DECISIONS.md, changes.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('s1',mode,part);
cfg = rx_config();
p = ofdm_params();
fx = fixed_config();
opt = struct('inputBits',[6 8 10 12],'ncoAmpBits',[8 10 12],'cordicIter',[8 12 16], ...
    'start',19,'step',0.5,'span',10,'nPackets',600,'mbps',54,'octets',100, ...
    'cfoMaxHz',200e3,'seed',1900,'cfg',cfg,'fx',fx);
if ctx.tiny, opt.nPackets = 4; opt.step = 2; end

names = {'float','default'};
list = {[],fx};
for field = ["inputBits","ncoAmpBits","cordicIter"]
    for v = opt.(field)
        if v ~= fx.(field)
            f2 = fx; f2.(field) = v;
            names{end+1} = sprintf('%s%d',field,v); %#ok<AGROW>
            list{end+1} = f2; %#ok<AGROW>
        end
    end
end

snrAt = NaN(1,numel(list));
est = 0;
spec = struct('mbps',opt.mbps,'octets',opt.octets,'cfoMaxHz',opt.cfoMaxHz);
for i = 1:numel(list)
    if ~exp_mine(ctx,i), continue; end
    o = opt; o.fx = list{i};
    [snrAt(i),curve,sec] = exp_snr_at_per(ctx,names{i},o, ...
        @(s,n) per_row(spec,s,opt.seed,n,list{i},cfg,p),opt.nPackets,opt.start,opt.step, ...
        0.1,opt.span);
    exp_csv(fullfile(ctx.decisions,['s1_curve_' names{i} '.csv']),curve,opt);
    est = est+sec*6*600;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

first = load(fullfile(ctx.decisions,'d8.mat'),'T');
T = table(); S = table();
groups = {'inputBits','ncoAmpBits','cordicIter'};
for g = 1:3
    field = groups{g};
    values = opt.(field);
    old = first.T(first.T.decision == "D8 "+field,:);
    assert(isequal(str2double(old.alternative),values(:)),'exp:s1','d8.mat does not match.');
    idx = zeros(1,numel(values));
    for k = 1:numel(values)
        if values(k) == fx.(field)
            idx(k) = 2;
        else
            idx(k) = find(strcmp(names,sprintf('%s%d',field,values(k))));
        end
    end
    loss54 = (snrAt(idx)-snrAt(1)).';
    loss = max(old.snrLossDb_value,loss54);
    loss(isnan(loss54)) = Inf;          % never reaches PER 10 % on the grid
    lossScore = exp_scale('D',[0; loss]);
    crit = [exp_crit('snrLossDb',0.45,loss,lossScore(2:end)), ...
        exp_crit('cfoRmsHz',0.25,old.cfoRmsHz_value,old.cfoRmsHz_score), ...
        exp_crit('cost',0.30,old.cost_value,old.cost_score)];
    [t,s] = exp_decide(['D8 ' field],string(values(:)),crit,old.cost_value, ...
        old.rejected,old.reason);
    t.snrLoss12Db = old.snrLossDb_value;
    t.snrLoss54Db = loss54;
    t.snrAtPer10_54 = snrAt(idx).';
    t.floatSnrAtPer10_54 = repmat(snrAt(1),numel(values),1);
    t.packetsPerSnrPoint = repmat(opt.nPackets,numel(values),1);
    T = [T; t]; S = [S; s]; %#ok<AGROW>
end
exp_save_decision(ctx,'s1',T,S,opt);
end

function e = per_row(spec, snr, seed, n, fx, cfg, p)
spec.snrDb = snr;
[y,info] = exp_packet(spec,seed,n);
if isempty(fx)
    res = receiver(y,cfg,p);
else
    res = receiver_fixed(y,cfg,p,fx);
end
o = exp_outcome(res,info,p);
e = double(o.packetError);
end
