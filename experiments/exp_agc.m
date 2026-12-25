function exp_agc(mode, part)
%EXP_AGC AGC: packet success against input level with a 10-bit converter.
%   exp_agc(mode,part). 100 octets, CFO within 200 kHz, 20 dB. 'Without': the
%   input goes straight into the converter and then into receiver. 'With': the
%   agc output goes into the same converter and receiver, and also into
%   receiver_fixed (inputGain 1). Writes agc_levels, agc_settling, agc_tests.txt
%   and agc_step.pdf. 0 dBFS is mean(|x|^2) = 1 over the packet.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('agc',mode,part);
cfg = rx_config();
p = ofdm_params();
agcCfg = agc_config();
opt = struct('levelDb',-70:10:10,'mbps',[12 36 12],'channel',{{'flat','flat','medium'}}, ...
    'snrDb',20,'bits',10,'nPackets',200,'octets',100,'cfoMaxHz',200e3,'seed',3100, ...
    'cfg',cfg,'agc',agcCfg);
if ctx.tiny, opt.nPackets = 2; end

unit = 0; est = 0;
rows = cell(numel(opt.levelDb),numel(opt.mbps));
for c = 1:numel(opt.mbps)
    for i = 1:numel(opt.levelDb)
        unit = unit+1; if ~exp_mine(ctx,unit), continue; end
        t = tic;
        rows{i,c} = exp_trials(ctx,sprintf('c%d_level%+03d',c,opt.levelDb(i)),opt,opt.nPackets, ...
            @(n) level_row(opt,c,opt.levelDb(i),n,cfg,p,agcCfg),100);
        est = est+toc(t)/opt.nPackets*200;
    end
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

T = table();
for c = 1:numel(opt.mbps)
    for i = 1:numel(opt.levelDb)
        r = rows{i,c};        % [perWithout perWith perFixed lastChange gain ripple]
        n = size(r,1);
        e = sum(r(:,1:3),1);
        T = [T; table(opt.mbps(c),string(opt.channel{c}),opt.levelDb(i),n, ...
            max(r(:,4)),mean(r(:,5)),max(r(:,6)),e(1)/n,e(2)/n,e(3)/n, ...
            exp_upper95(e(1),n),exp_upper95(e(2),n),exp_upper95(e(3),n), ...
            'VariableNames',{'mbps','channel','inputDbfs','packets','settlingSamples', ...
            'finalGainDb','gainChangeAfterLtfDb','perWithoutAgc','perWithAgc', ...
            'perAgcFixed','perUpper95Without','perUpper95With','perUpper95Fixed'})]; %#ok<AGROW>
    end
end
exp_write(ctx.out,'agc_levels',T,opt);
settling(ctx,agcCfg,opt.seed);
step_figure(ctx,agcCfg,opt.seed);
checks(ctx,cfg,p,agcCfg,opt.seed);
end

function row = level_row(opt, c, level, n, cfg, p, agcCfg)
[y,info,truth] = exp_packet(struct('mbps',opt.mbps(c),'channel',opt.channel{c}, ...
    'snrDb',opt.snrDb,'octets',opt.octets,'cfoMaxHz',opt.cfoMaxHz), ...
    opt.seed+10*c,n);
x = y*sqrt(10^(level/10)/truth.sigPower);
adc = fixed_config();
adc.inputBits = opt.bits;
adc.inputGain = 1;
convert = @(v) fx_quantize_input(v,adc)/2^(opt.bits-1);
[z,gain] = agc(x,agcCfg);
a = exp_outcome(receiver(convert(x),cfg,p),info,p);
b = exp_outcome(receiver(convert(z),cfg,p),info,p);
f = exp_outcome(receiver_fixed(z,cfg,p,adc),info,p);
start = truth.packetStart;
last = find(diff(gain(start:start+400)) ~= 0,1,'last');
if isempty(last), last = 0; end
ltf = start+160;
stop = min(numel(gain),truth.packetStart+400+80*info.Nsym-1);
row = [a.packetError b.packetError f.packetError last gain(ltf) ...
    max(gain(ltf:stop))-min(gain(ltf:stop))];
end

function settling(ctx, agcCfg, seed)
% Samples until the gain is within 1 dB of its final value, STF tone, no noise.
p = ofdm_params();
x = tx_stf(p);
x = repmat(x(1:16),40,1);
x = x/sqrt(mean(abs(x(1:16)).^2));
c = agcCfg; c.acquireBlocks = 20;
T = table();
for level = [-60 -40 -20 0]
    for mu = [0.5 1]
        c.loopGain = mu;
        [~,g] = agc(x*10^(level/20),c);
        goal = c.targetDb-level;
        first = find(abs(g-goal) <= 1+1e-9,1)-1;
        if isempty(first), first = NaN; end
        T = [T; table(level,mu,goal-c.initialGainDb,first,g(end), ...
            'VariableNames',{'inputDbfs','loopGain','initialErrorDb', ...
            'samplesTo1dB','finalGainDb'})]; %#ok<AGROW>
    end
end
exp_write(ctx.out,'agc_settling',T,struct('agc',agcCfg,'acquireBlocks',20,'seed',seed));
end

function step_figure(ctx, agcCfg, seed)
% A weak packet and a much stronger one: input, output and gain.
spec = struct('snrDb',30,'octets',60,'nBefore',[200 200],'nAfter',200);
[y1,~,t1] = exp_packet(spec,seed+1,1);
[y2,~,t2] = exp_packet(spec,seed+1,2);
x = [y1*sqrt(10^(-40/10)/t1.sigPower); y2*sqrt(10^(-10/10)/t2.sigPower)];
[y,g] = agc(x,agcCfg);
n = 0:numel(x)-1;
f = exp_fig(14,12);
tl = tiledlayout(f,3,1,'TileSpacing','compact','Padding','compact');
data = {abs(x), abs(y), g};
label = {'Input |x|','Output |y|','Gain (dB)'};
for i = 1:3
    ax = nexttile(tl);
    plot(ax,n,data{i},'-','LineWidth',0.6);
    ylabel(ax,label{i}); xlim(ax,[0 n(end)]);
end
xlabel(ax,'Sample (packets at -40 and -10 dBFS)');
exp_export(f,ctx,'agc_step.pdf');
end

function checks(ctx, cfg, p, agcCfg, seed)
% Zero input, noise only and the gain limits.
fid = fopen(fullfile(ctx.out,'agc_tests.txt'),'w');
closer = onCleanup(@() fclose(fid));
fprintf(fid,'AGC behaviour checks, seed %d.\n',seed+2);
[y,g] = agc(zeros(4000,1),agcCfg);
fprintf(fid,'Zero input: output all zero %d, all finite %d, final gain %g dB.\n', ...
    all(y == 0),all(isfinite(y)) && all(isfinite(g)),g(end));
for level = [-90 -40 -15]
    [y,g] = agc(10^(level/20)*exp_noise(4000,seed+2,1),agcCfg);
    fprintf(fid,['Noise only at %d dBFS: final gain %.1f dB, gain change in the last ' ...
        '2000 samples %.2f dB, output %.1f dBFS.\n'],level,g(end), ...
        max(g(2001:end))-min(g(2001:end)),10*log10(mean(abs(y(2001:end)).^2)));
end
[~,g] = agc(10^(60/20)*exp_noise(4000,seed+2,2),agcCfg);
fprintf(fid,'Input at +60 dBFS: final gain %g dB (limit %g dB).\n',g(end),agcCfg.minGainDb);
fired = [0 0];
for n = 1:500
    x = 10^(-30/20)*exp_noise(4000,seed+3,n);
    a = detect_packet(x,cfg,p);
    b = detect_packet(agc(x,agcCfg),cfg,p);
    fired = fired+[a.found b.found];
end
fprintf(fid,'Noise-only buffers of 4000 samples: 500, detections without AGC %d, with AGC %d.\n', ...
    fired);
end
