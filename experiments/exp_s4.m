function exp_s4(mode, part)
%EXP_S4 Check of the final word lengths together before the final runs.
%   exp_s4(mode,part). Floating point against input/NCO amplitude/CORDIC =
%   8/8/8 and 10/8/8: SNR at PER 10 % at 54 and 12 Mbit/s on flat and medium
%   (100 octets, 600 packets per point, same packets), and the RMS CFO error at
%   20 dB. Rule (docs/DECISIONS.md, final choices): if 8/8/8 loses more than
%   0.5 dB on flat or medium, inputBits becomes 10.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('s4',mode,part);
cfg = rx_config();
p = ofdm_params();
fx8 = fixed_config();
fx8.inputBits = 8; fx8.ncoAmpBits = 8; fx8.cordicIter = 8;
fx10 = fx8; fx10.inputBits = 10;
names = {'float','b8a8c8','b10a8c8'};
list = {[],fx8,fx10};
opt = struct('mbps',[54 54 12 12],'channel',{{'flat','medium','flat','medium'}}, ...
    'start',[18.5 24 5 7],'step',0.5,'span',14,'nPackets',600,'nCfo',600, ...
    'octets',100,'cfoMaxHz',200e3,'seed',2700,'cfg',cfg,'fx8',fx8,'fx10',fx10);
if ctx.tiny, opt.nPackets = 4; opt.nCfo = 4; opt.step = 2; end
nc = numel(opt.mbps);
nf = numel(list);

snrAt = NaN(nc,nf); rmsHz = NaN(nc,nf); internal = zeros(nc,nf); clips = zeros(nc,nf);
unit = 0; est = 0;
for i = 1:nc
    spec = struct('mbps',opt.mbps(i),'channel',opt.channel{i},'octets',opt.octets, ...
        'cfoMaxHz',opt.cfoMaxHz);
    for k = 1:nf
        unit = unit+1; if ~exp_mine(ctx,unit), continue; end
        key = sprintf('m%02d_%s_%s',opt.mbps(i),opt.channel{i},names{k});
        [snrAt(i,k),curve,sec] = exp_snr_at_per(ctx,key,opt, ...
            @(s,n) per_row(spec,s,opt.seed+i,n,list{k},cfg,p),opt.nPackets,opt.start(i), ...
            opt.step,0.1,opt.span);
        exp_csv(fullfile(ctx.decisions,['s4_curve_' key '.csv']),curve,opt);
        t = tic;
        s20 = spec; s20.snrDb = 20;
        r = exp_trials(ctx,['cfo_' key],opt,opt.nCfo, ...
            @(n) cfo_row(s20,opt.seed+10+i,n,list{k},cfg,p),100);
        rmsHz(i,k) = sqrt(mean(r(~isnan(r(:,1)),1).^2));
        internal(i,k) = sum(r(:,2));
        clips(i,k) = sum(r(:,3));
        est = est+sec*5*600+toc(t)/opt.nCfo*600;
    end
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

T = table();
for i = 1:nc
    for k = 1:nf
        T = [T; table(opt.mbps(i),string(opt.channel{i}),string(names{k}),snrAt(i,k), ...
            snrAt(i,k)-snrAt(i,1),rmsHz(i,k),internal(i,k),clips(i,k),opt.nPackets, ...
            opt.nCfo,'VariableNames',{'mbps','channel','config','snrAtPer10','lossDb', ...
            'cfoRmsHz20dB','internalSaturations','inputClips','packetsPerSnrPoint', ...
            'cfoPackets'})]; %#ok<AGROW>
    end
end
exp_write(ctx.decisions,'s4',T,opt);
disp(T);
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
% [CFO error, internal saturations, input clips] of one packet.
[y,~,truth] = exp_packet(spec,seed,n);
internal = 0; clips = 0;
if isempty(fx)
    res = receiver(y,cfg,p);
else
    res = receiver_fixed(y,cfg,p,fx);
    clips = res.overflow.input;
    internal = res.overflowCount-clips;
end
e = NaN;
if ~isempty(res.cfoTotal), e = res.cfoTotal-truth.cfoHz; end
row = [e internal clips];
end
