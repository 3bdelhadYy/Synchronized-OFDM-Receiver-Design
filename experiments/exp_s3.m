function exp_s3(mode, part)
%EXP_S3 Supplementary check S3: LTF timing with a late strongest path.
%   exp_s3(mode,part). Taps 0.5 at delay 0, 1 at delay 4 (strongest), 0.35 at
%   delay 8, fixed phases 0, 0.8, -1.1 rad, unit energy. 'pair' against
%   'firstpath' on the same packets: timing error e (estimate - first path),
%   failure outside backoff-16+8 <= e <= backoff, and PER of the whole receiver
%   at 12 and 54 Mbit/s, for both CP modes in question (multi, first).
%   Rule: if one method has more than 2 percentage points more packet errors
%   (mean over the conditions), the tie of D4 goes to the other.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('s3',mode,part);
cfg = rx_config();
p = ofdm_params();
exp_check_chain();
h = zeros(9,1);
h([1 5 9]) = [0.5; exp(0.8i); 0.35*exp(-1.1i)];
h = h/norm(h);
opt = struct('methods',{{'pair','firstpath'}},'cpModes',{{'multi','first'}}, ...
    'mbps',[12 12 12 54 54 54],'snr',[7 10 25 23 26 35],'nPackets',1000,'octets',100, ...
    'cfoMaxHz',200e3,'tapDelays',[0 4 8],'tapAbs',abs(h([1 5 9])).', ...
    'tapPhase',[0 0.8 -1.1],'seed',2600,'cfg',cfg);
if ctx.tiny, opt.nPackets = 4; end
nc = numel(opt.snr);

rows = cell(nc,1);
est = 0;
for i = 1:nc
    if ~exp_mine(ctx,i), continue; end
    spec = struct('h',h,'mbps',opt.mbps(i),'snrDb',opt.snr(i),'octets',opt.octets, ...
        'cfoMaxHz',opt.cfoMaxHz);
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('m%02d_snr%02d',opt.mbps(i),opt.snr(i)),opt, ...
        opt.nPackets,@(n) packet_row(spec,opt,opt.seed+i,n,cfg,p),100);
    est = est+toc(t)/opt.nPackets*1000;
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

early = cfg.backoff-p.Ncp+numel(h)-1;
T = table(); H = table();
for i = 1:nc
    r = rows{i};          % [e_pair e_first per(method, cpMode)]
    for a = 1:2
        e = r(~isnan(r(:,a)),a);
        fail = sum(~(e >= early & e <= cfg.backoff));
        perModes = mean(r(:,2+a+[0 2]),1);
        T = [T; table(string(opt.methods{a}),opt.mbps(i),opt.snr(i),size(r,1),numel(e), ...
            fail/numel(e),exp_upper95(fail,numel(e)),median(e),perModes(1),perModes(2), ...
            'VariableNames',{'method','mbps','snrDb','packets','detected', ...
            'timingFailureRate','timingFailureUpper95','medianError', ...
            'perCpMulti','perCpFirst'})]; %#ok<AGROW>
        for v = unique(e).'
            H = [H; table(string(opt.methods{a}),opt.mbps(i),opt.snr(i),v,sum(e == v), ...
                'VariableNames',{'method','mbps','snrDb','errorSamples','count'})]; %#ok<AGROW>
        end
    end
end
exp_write(ctx.decisions,'s3',T,opt);
exp_csv(fullfile(ctx.decisions,'s3_timing_histogram.csv'),H,opt);
disp(T);
for m = {'perCpMulti','perCpFirst'}
    d = mean(T.(m{1})(T.method == "pair"))-mean(T.(m{1})(T.method == "firstpath"));
    fprintf('S3 %s: PER of pair minus firstpath %.2f percentage points.\n',m{1},100*d);
end
end

function row = packet_row(spec, opt, seed, n, cfg, p)
[y,info,truth] = exp_packet(spec,seed,n);
e = NaN(1,2);
per = ones(2,2);                    % method x CP mode
for a = 1:2
    cfg.ltfMethod = opt.methods{a};
    base = exp_sync_chain(y,cfg,p);
    if base.det.found && ~isempty(base.ltf.ltf1Start)
        e(a) = base.ltf.ltf1Start-truth.ltf1Start;
    end
    if isempty(base.yFine), continue; end
    for c = 1:2
        cfg.cpMode = opt.cpModes{c};
        o = exp_outcome(demod_decode(base,cfg,p),info,p);
        per(a,c) = o.packetError;
    end
end
row = [e per(:).'];
end
