function exp_figs(mode, part)
%EXP_FIGS Illustration figures of the unit-result chapter.
%   exp_figs(mode,part): stf_metric, ltf_correlation, cp_metric,
%   channel_estimate (with the MSE against 32 sigma^2) and constellation.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('figs',mode,part);
if ~exp_mine(ctx,1), return; end
cfg = rx_config();
p = ofdm_params();
seed = 6100;
nMse = 2000; if ctx.tiny, nMse = 10; end

% STF metric, clean and noisy packet.
f = exp_fig(14,8); ax = axes(f);
snr = [Inf 5];
for i = 1:2
    y = exp_packet(struct('snrDb',snr(i),'nBefore',[200 200],'cfoHz',100e3),seed,1);
    [~,M] = stf_metric(y,cfg.stfL,16);
    h(i) = plot(ax,1:600,M(1:600),exp_style(i),'Marker','none'); %#ok<AGROW>
end
h(3) = yline(ax,cfg.stfThreshold,':','LineWidth',1.2);
xlabel(ax,'Start index d (samples), packet begins at 201'); ylabel(ax,'M(d)'); ylim(ax,[0 1.05]);
legend(ax,h,{'no noise','SNR 5 dB',sprintf('threshold %.1f',cfg.stfThreshold)},'Location','northeast');
exp_export(f,ctx,'stf_metric.pdf');

% LTF correlation, flat and multipath.
f = exp_fig(14,11);
tl = tiledlayout(f,2,1,'TileSpacing','compact','Padding','compact');
ch = {'flat','medium'};
for i = 1:2
    [y,~,truth] = exp_packet(struct('channel',ch{i},'snrDb',20,'nBefore',[200 200]),seed,2);
    res = exp_sync_chain(y,cfg,p);
    d = res.ltf.d; rho = res.ltf.rho;
    pair = rho(1:end-64)+rho(65:end);
    ax = nexttile(tl);
    a = plot(ax,d-truth.ltf1Start,rho,'-');
    b = plot(ax,d(1:end-64)-truth.ltf1Start,pair,'--');
    xlim(ax,[-90 100]); ylim(ax,[0 2.1]);
    title(ax,[ch{i} ' channel, 20 dB'],'FontWeight','normal');
    xlabel(ax,'d - true LTF1 start (samples)'); ylabel(ax,'Metric');
    legend(ax,[a b],{'\rho(d)','\Lambda(d)'},'Location','northwest');
end
exp_export(f,ctx,'ltf_correlation.pdf');

% CP metric over the search region.
f = exp_fig(14,8); ax = axes(f);
ch = {'flat','short','medium','long'};
wide = cfg; wide.cpSearch = 16;
for i = 1:numel(ch)
    [y,~,truth] = exp_packet(struct('channel',ch{i},'snrDb',20,'octets',200),seed,3);
    y = correct_cfo(y,truth.cfoHz,p.fs);
    s = cp_timing(y,truth.signalStart,8,wide,p);
    plot(ax,s.offsets,s.metric,exp_style(i));
end
xline(ax,[-cfg.cpSearch cfg.cpSearch],':');
xlabel(ax,'Offset o from the true symbol start (samples)'); ylabel(ax,'\mu(o)');
legend(ax,ch,'Location','south');
exp_export(f,ctx,'cp_metric.pdf');

% Channel estimate and its mean squared error.
snrs = 0:5:30;
mse = zeros(size(snrs)); theory = mse;
tLoop = tic;
for i = 1:numel(snrs)
    acc = 0;
    for n = 1:nMse
        [y,~,truth] = exp_packet(struct('channel','medium','snrDb',snrs(i),'cfoHz',0, ...
            'nBefore',[100 100]),seed+1,n);
        H = estimate_channel(y,truth.ltf1Start,cfg.backoff,p);
        Ht = true_h(truth,cfg,p);
        acc = acc+mean(abs(H(p.activeBins)-Ht(p.activeBins)).^2);
        theory(i) = theory(i)+32*truth.noiseVar/nMse;
    end
    mse(i) = acc/nMse;
end
tLoop = toc(tLoop);
[y,~,truth] = exp_packet(struct('channel','medium','snrDb',20,'cfoHz',0),seed+2,1);
H = estimate_channel(y,truth.ltf1Start,cfg.backoff,p);
Ht = true_h(truth,cfg,p);
f = exp_fig(14,11);
tl = tiledlayout(f,2,1,'TileSpacing','compact','Padding','compact');
ax = nexttile(tl);
plot(ax,p.activeSc,abs(Ht(p.activeBins)),'-');
plot(ax,p.activeSc,abs(H(p.activeBins)),'x');
xlabel(ax,'Subcarrier index k'); ylabel(ax,'|H(k)|');
ylim(ax,[0 2.2]);
legend(ax,{'true','estimate, 20 dB'},'Location','north','Orientation','horizontal');
ax = nexttile(tl); ax.YScale = 'log';
plot(ax,snrs,mse,'o');
plot(ax,snrs,theory,'-');
xlabel(ax,'SNR (dB)'); ylabel(ax,'MSE of the estimate');
legend(ax,{'measured','32\sigma^2'},'Location','northeast');
exp_export(f,ctx,'channel_estimate.pdf');
exp_write(ctx.out,'channel_mse',table(snrs.',mse.',theory.', ...
    'VariableNames',{'snrDb','mse','theory'}),struct('packets',nMse,'seed',seed+1,'channel','medium'));

% Constellation before and after equalization.
[y,info] = exp_packet(struct('mbps',24,'channel','medium','snrDb',22,'octets',200),seed+3,1);
res = receiver(y,cfg,p);
assert(~isempty(res.Xeq),'exp:figs','The constellation packet was lost.');
f = exp_fig(14,7);
tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
data = {res.Yraw(p.dataBins,:), res.Xeq(p.dataBins,:)./res.g(p.dataBins)};
ttl = {'before equalization','after equalization and tracking'};
for i = 1:2
    ax = nexttile(tl);
    plot(ax,real(data{i}(:)),imag(data{i}(:)),'.','MarkerSize',3,'Color',[0.45 0.45 0.45]);
    if i == 2
        plot(ax,real(info.dataSyms(:)),imag(info.dataSyms(:)),'k+','MarkerSize',7,'LineWidth',1.2);
        legend(ax,{'received','sent'},'Location','southoutside','Orientation','horizontal');
    end
    axis(ax,'equal'); title(ax,ttl{i},'FontWeight','normal');
    xlabel(ax,'In phase'); ylabel(ax,'Quadrature');
end
exp_export(f,ctx,'constellation.pdf');
exp_estimate(ctx,toc(ctx.started)+tLoop*(2000/nMse-1));
end

function H = true_h(truth, cfg, p)
% Channel the estimator should see: the FFT of h with the back-off phase slope.
k = [0:31, -32:-1].';
H = fft(truth.h,p.Nfft).*exp(-1i*2*pi*k*cfg.backoff/p.Nfft);
end
