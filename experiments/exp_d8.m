function exp_d8(mode, part)
%EXP_D8 Decision D8: input bits, NCO amplitude bits, CORDIC iterations.
%   exp_d8(mode,part). One parameter at a time, the others at fixed_config.
%   SNR loss at PER 10 % against floating point (12 Mbit/s, 100 octets, flat),
%   RMS CFO error at 20 dB, hardware cost. Rejected if an internal signal
%   saturates (overflowCount minus input clips) at the nominal level; input
%   clips are reported, not a reason to reject (docs/DECISIONS.md, changes).
%   All configurations receive the same packets.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d8',mode,part);
cfg = rx_config();
p = ofdm_params();
fx = fixed_config();
opt = struct('inputBits',[6 8 10 12],'ncoAmpBits',[8 10 12],'cordicIter',[8 12 16], ...
    'start',4,'step',0.5,'nPackets',600,'nCfo',600,'mbps',12,'octets',100, ...
    'cfoMaxHz',200e3,'seed',1800,'cfg',cfg,'fx',fx);
if ctx.tiny, opt.nPackets = 4; opt.nCfo = 4; opt.step = 2; end

% Configurations: floating point, the default, and one change at a time.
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

nc = numel(list);
snrAt = NaN(1,nc); rmsHz = NaN(1,nc); sat = NaN(1,nc);
clips = NaN(1,nc); clipRate = NaN(1,nc);
est = 0;
spec = struct('mbps',opt.mbps,'octets',opt.octets,'cfoMaxHz',opt.cfoMaxHz);
for i = 1:nc
    if ~exp_mine(ctx,i), continue; end
    o = opt; o.fx = list{i};
    [v,curve,sec] = exp_snr_at_per(ctx,names{i},o, ...
        @(s,n) per_row(spec,s,opt.seed,n,list{i},cfg,p),opt.nPackets,opt.start,opt.step);
    snrAt(i) = v;
    exp_csv(fullfile(ctx.decisions,['d8_curve_' names{i} '.csv']),curve,opt);
    t = tic;
    s20 = spec; s20.snrDb = 20;
    r = exp_trials(ctx,['cfo_' names{i}],o,opt.nCfo, ...
        @(n) cfo_row(s20,opt.seed+1,n,list{i},cfg,p),100);
    rmsHz(i) = sqrt(mean(r(~isnan(r(:,1)),1).^2));
    sat(i) = sum(r(:,2));
    clips(i) = sum(r(:,3));
    % Clipped I or Q values among all converted ones.
    clipRate(i) = clips(i)/sum(r(:,4));
    est = est+sec*5*600+toc(t)/opt.nCfo*600;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

T = table(); S = table();
groups = {'inputBits','ncoAmpBits','cordicIter'};
for g = 1:3
    field = groups{g};
    values = opt.(field);
    idx = zeros(1,numel(values));
    for k = 1:numel(values)
        if values(k) == fx.(field)
            idx(k) = 2;
        else
            idx(k) = find(strcmp(names,sprintf('%s%d',field,values(k))));
        end
    end
    % Scales D and C take floating point as the best, so it joins the scaling.
    with = [1 idx];
    loss = (snrAt(with)-snrAt(1)).';
    lossScore = exp_scale('D',loss);
    ratio = rmsHz(with).'/rmsHz(1);
    syncScore = 5-sum(ratio > [1.1 1.5 2 4]+1e-9,2);
    switch g
        case 1, cost = values(:).^2;                  % correlator multipliers
        case 2, cost = fx.inputBits*values(:);        % NCO multipliers
        case 3, cost = values(:);                     % CORDIC stages
    end
    crit = [exp_crit('snrLossDb',0.45,loss(2:end),lossScore(2:end)), ...
        exp_crit('cfoRmsHz',0.25,rmsHz(idx),syncScore(2:end)), ...
        exp_crit('cost',0.30,cost,exp_scale('B',cost))];
    rejected = sat(idx).' > 0;
    reason = strings(numel(values),1);
    reason(rejected) = "internal signal saturates at the nominal input level";
    [t,s] = exp_decide(['D8 ' field],string(values(:)),crit,cost,rejected,reason);
    t.internalSaturations = sat(idx).';
    t.inputClips = clips(idx).';
    t.inputClipRate = clipRate(idx).';
    t.snrAtPer10 = snrAt(idx).';
    t.floatSnrAtPer10 = repmat(snrAt(1),numel(values),1);
    t.floatCfoRmsHz = repmat(rmsHz(1),numel(values),1);
    t.packetsPerSnrPoint = repmat(opt.nPackets,numel(values),1);
    t.cfoPackets = repmat(opt.nCfo,numel(values),1);
    T = [T; t]; S = [S; s]; %#ok<AGROW>
end
exp_save_decision(ctx,'d8',T,S,opt);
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

function row = cfo_row(spec, seed, n, fx, cfg, p)
[y,~,truth] = exp_packet(spec,seed,n);
sat = 0;
clips = 0;
if isempty(fx)
    res = receiver(y,cfg,p);
else
    res = receiver_fixed(y,cfg,p,fx);
    clips = res.overflow.input;
    sat = res.overflowCount-clips;
end
e = NaN;
if ~isempty(res.cfoTotal), e = res.cfoTotal-truth.cfoHz; end
row = [e sat clips 2*numel(y)];
end
