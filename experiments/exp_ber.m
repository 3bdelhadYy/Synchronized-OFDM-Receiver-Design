function exp_ber(mode, part)
%EXP_BER BER and PER against SNR: all eight rates on flat, 12/24/54 on medium.
%   exp_ber(mode,part). 1000-octet PSDU, random CFO within +-200 kHz, random
%   start offset, rx_config defaults, the whole receiver (simulate_link).
%   An SNR point uses batches of 100 packets until it has 100 packet errors
%   (lost packets included) or 500 packets, so no point rests on a few packets
%   although bit errors come in bursts. The 1 dB grid grows downwards until
%   BER >= 0.1 (or 90 % of the packets are lost) and upwards to the first point
%   without any error.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('ber',mode,part);
cfg = rx_config();
rates = [6 9 12 18 24 36 48 54];
mp = [12 24 54];
curves = struct('mbps',num2cell([rates mp]), ...
    'channel',[repmat({'flat'},1,8), repmat({'medium'},1,3)], ...
    'start',num2cell([3 6 6 9 12 15 20 21, 10 16 25]));
opt = struct('octets',1000,'cfoMaxHz',200e3,'nBefore',[50 300],'maxPackets',500, ...
    'minPacketErrors',100,'batch',100,'stepDb',1,'seed',4100,'cfg',cfg);
if ctx.tiny
    opt.maxPackets = 4; opt.batch = 4;
end

T = table();
fullSeconds = 0;
for c = 1:numel(curves)
    if ~exp_mine(ctx,c), continue; end
    cv = curves(c);
    rows = [];
    % Upwards from the start value to the first error-free point, then down.
    snr = cv.start;
    while snr <= 45
        r = point(snr);
        rows = [rows; r.row]; %#ok<AGROW>
        if r.row.nErrors == 0 && r.row.nLost == 0, break; end
        snr = snr+opt.stepDb;
    end
    snr = cv.start-opt.stepDb;
    low = rows(1,:);
    while ~(low.ber >= 0.1 || low.nLost > 0.9*low.nPackets) && snr >= -8
        r = point(snr);
        low = r.row;
        rows = [low; rows]; %#ok<AGROW>
        snr = snr-opt.stepDb;
    end
    T = [T; rows]; %#ok<AGROW>
    fprintf('%2d Mbit/s %-6s: %d points, %g to %g dB\n',cv.mbps,cv.channel, ...
        height(rows),rows.snrDb(1),rows.snrDb(end));
end

exp_estimate(ctx,fullSeconds);
if ~isempty(ctx.part), return; end
T = sortrows(T,{'channel','mbps','snrDb'});
exp_write(ctx.out,'ber',T,opt);
plot_rates(ctx,T,'ber','ber_flat.pdf','BER');
plot_rates(ctx,T,'per','per_flat.pdf','PER');
plot_multipath(ctx,T,mp);

    function r = point(snrDb)
        key = sprintf('%s_%02d_snr%+05.1f',cv.channel,cv.mbps,snrDb);
        seed = [opt.seed+c, round(snrDb)+100];
        n = 0; data = [];
        t = tic;
        while n < opt.maxPackets && (isempty(data) || sum(data(:,4)) < opt.minPacketErrors)
            n = min(n+opt.batch,opt.maxPackets);
            data = exp_trials(ctx,key,opt,n,@(k) packet(cv,snrDb,[seed k],opt,cfg),opt.batch);
        end
        nPackets = size(data,1);
        nLost = sum(data(:,1));
        got = data(:,1) == 0;
        nErrors = sum(data(got,2));
        nBits = sum(data(got,3));
        nPacketErrors = sum(data(got,4));
        failed = nLost+nPacketErrors;
        ber = nErrors/nBits;
        berUpper95 = NaN;
        if nBits > 0, berUpper95 = exp_upper95(nErrors,nBits); end
        per = failed/nPackets;
        % Full-run cost guessed from this speed and error rate.
        fullN = min(500,max(100,100/max(per,1e-3)));
        fullSeconds = fullSeconds+toc(t)/nPackets*fullN;
        r.row = table(cv.mbps,string(cv.channel),snrDb,nPackets,nLost,nPacketErrors, ...
            nBits,nErrors,ber,berUpper95,per,exp_upper95(failed,nPackets), ...
            'VariableNames',{'mbps','channel','snrDb','nPackets','nLost', ...
            'nPacketErrors','nBits','nErrors','ber','berUpper95','per','perUpper95'});
    end
end

function row = packet(cv, snrDb, seed, opt, cfg)
s = RandStream('mrg32k3a','Seed',seed(1));
s.Substream = seed(2)*2^20+seed(3);
sim = struct('mbps',cv.mbps,'lengthOctets',opt.octets,'channel',cv.channel, ...
    'snrDb',snrDb,'cfoHz',opt.cfoMaxHz*(2*rand(s)-1), ...
    'nBefore',randi(s,opt.nBefore),'seed',seed);
m = simulate_link(sim,cfg).m;
errors = m.bitErrors;
if m.lost, errors = 0; end
row = [m.lost, errors, m.nBits, ~m.lost && errors > 0];
end

function plot_rates(ctx, T, field, file, label)
% One panel per modulation: its two code rates, and for BER the uncoded theory
% of the same modulation at the same SNR (ideal receiver, per-subcarrier SNR
% 64/52 above the sample SNR).
names = {'BPSK','QPSK','16-QAM','64-QAM'};
pairs = [6 9; 12 18; 24 36; 48 54];
order = [2 4 16 64];
f = exp_fig(16,12);
tl = tiledlayout(f,2,2,'TileSpacing','compact','Padding','compact');
for k = 1:4
    ax = nexttile(tl);
    ax.YScale = 'log';
    h = gobjects(0); text = {};
    lo = inf; hi = -inf;
    for j = 1:2
        t = T(T.mbps == pairs(k,j) & T.channel == "flat",:);
        if isempty(t), continue; end
        lo = min(lo,min(t.snrDb)); hi = max(hi,max(t.snrDb));
        h(end+1) = curve(ax,t,field,exp_style(j)); %#ok<AGROW>
        text{end+1} = sprintf('%d Mbit/s',pairs(k,j)); %#ok<AGROW>
    end
    if strcmp(field,'ber') && isfinite(lo)
        snr = lo:0.25:hi;
        g = 10.^(snr/10)*64/52;
        M = order(k);
        if M == 2
            pb = 0.5*erfc(sqrt(g));
        elseif M == 4
            pb = 0.5*erfc(sqrt(g/2));
        else
            pb = 4/log2(M)*(1-1/sqrt(M))*0.5*erfc(sqrt(3*g/(2*(M-1))));
        end
        h(end+1) = plot(ax,snr,pb,':','LineWidth',1.2); %#ok<AGROW>
        text{end+1} = 'uncoded, theory'; %#ok<AGROW>
    end
    if strcmp(field,'ber'), ylim(ax,[1e-7 1]); else, ylim(ax,[1e-3 1.2]); end
    title(ax,names{k},'FontWeight','normal');
    xlabel(ax,'SNR (dB)'); ylabel(ax,label);
    if ~isempty(h), legend(ax,h,text,'Location','southwest'); end
end
exp_export(f,ctx,file);
end

function h = curve(ax, t, field, style)
% Measured points joined by a line; error-free points are upper bounds, drawn as
% separate down triangles.
y = t.(field);
y(y == 0) = NaN;
h = plot(ax,t.snrDb,y,style);
z = t.(field) == 0;
upper = t.([field 'Upper95']);
plot(ax,t.snrDb(z),upper(z),'v','MarkerFaceColor','w','MarkerSize',6);
end

function plot_multipath(ctx, T, rates)
f = exp_fig(14,9);
ax = axes(f);
ax.YScale = 'log';
h = gobjects(0); text = {};
for j = 1:numel(rates)
    t = T(T.mbps == rates(j) & T.channel == "medium",:);
    if isempty(t), continue; end
    h(end+1) = curve(ax,t,'ber',exp_style(j)); %#ok<AGROW>
    text{end+1} = sprintf('%d Mbit/s, medium',rates(j)); %#ok<AGROW>
end
ylim(ax,[1e-7 1]);
xlabel(ax,'SNR (dB)'); ylabel(ax,'BER');
h(end+1) = plot(ax,NaN,NaN,'v','MarkerFaceColor','w');
text{end+1} = '95 % upper bound (no errors)';
legend(ax,h,text,'Location','southwest');
exp_export(f,ctx,'ber_multipath.pdf');
end
