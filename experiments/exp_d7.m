function exp_d7(mode, part)
%EXP_D7 Decision D7: pilot phase tracking on or off.
%   exp_d7(mode,part). 12 Mbit/s. Long packets: 1500 octets, medium, 20 dB.
%   Short packets: 100 octets, flat, 6 and 10 dB. EVM: mean of the long packets
%   and of 100-octet flat packets at 20 dB, over packets decoded by both.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('d7',mode,part);
cfg = rx_config();
p = ofdm_params();
exp_check_chain();
opt = struct('tracking',[true false],'channel',{{'medium','flat','flat','flat'}}, ...
    'snr',[20 6 10 20],'octets',[1500 100 100 100],'nPackets',[1000 2000 2000 500], ...
    'mbps',12,'cfoMaxHz',200e3,'seed',1700,'cfg',cfg);
full = opt.nPackets;
if ctx.tiny, opt.nPackets = [3 4 4 4]; end
nc = numel(opt.snr);

rows = cell(nc,1);
est = 0;
for i = 1:nc
    if ~exp_mine(ctx,i), continue; end
    spec = struct('channel',opt.channel{i},'snrDb',opt.snr(i),'mbps',opt.mbps, ...
        'octets',opt.octets(i),'cfoMaxHz',opt.cfoMaxHz);
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('c%d',i),opt,opt.nPackets(i), ...
        @(n) packet_row(spec,opt,opt.seed+i,n,cfg,p),100);
    est = est+toc(t)/opt.nPackets(i)*full(i);
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

per = zeros(2,nc); evm = NaN(2,nc);
for i = 1:nc
    r = rows{i};
    per(:,i) = mean(r(:,1:2),1).';
    both = ~any(isnan(r(:,3:4)),2);
    evm(:,i) = 10*log10(mean(r(both,3:4),1)).';
end
longPer = per(:,1);
shortPer = mean(per(:,2:3),2);
evmDb = mean(evm(:,[1 4]),2);
d = evmDb-min(evmDb);
evmScore = 1+2*(d <= 3)+2*(d <= 0.5);
cost = double(opt.tracking(:));
costScore = 5-2*cost;
crit = [exp_crit('longPer',0.45,longPer,exp_scale('A',longPer)), ...
    exp_crit('shortPer',0.20,shortPer,exp_scale('A',shortPer)), ...
    exp_crit('evmDb',0.15,evmDb,evmScore), ...
    exp_crit('tracks',0.20,cost,costScore)];
[T,S] = exp_decide('D7',["tracking on";"tracking off"],crit,cost);
for i = 1:nc
    T.(sprintf('per_%s%ddB_%doct',opt.channel{i},opt.snr(i),opt.octets(i))) = per(:,i);
    T.(sprintf('evm_%s%ddB_%doct',opt.channel{i},opt.snr(i),opt.octets(i))) = evm(:,i);
end
T.packetsLong = repmat(opt.nPackets(1),2,1);
T.packetsShortPerSnr = repmat(opt.nPackets(2),2,1);
exp_save_decision(ctx,'d7',T,S,opt);
end

function row = packet_row(spec, opt, seed, n, cfg, p)
[y,info] = exp_packet(spec,seed,n);
base = exp_sync_chain(y,cfg,p);
per = [1 1]; evm = [NaN NaN];
if ~isempty(base.yFine)
    for a = 1:2
        cfg.pilotTracking = opt.tracking(a);
        o = exp_outcome(demod_decode(base,cfg,p),info,p);
        per(a) = o.packetError;
        evm(a) = o.evm;
    end
end
row = [per evm];
end
