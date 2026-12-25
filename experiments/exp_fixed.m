function exp_fixed(mode, part)
%EXP_FIXED Fixed-point synchronizer against floating point.
%   exp_fixed(mode,part): PER and BER for 6, 8, 10 and 12 input bits
%   (fixed_inputbits, fixed_ber.pdf), CFO error against CORDIC and NCO word
%   lengths (fixed_nco, fixed_cfo_error.pdf), differences of intermediate
%   results (fixed_compare) and the check against the fi reference
%   (fixed_bitexact.txt). 12 Mbit/s, 100 octets, same packets for all.

if nargin < 1, mode = 'full'; end
if nargin < 2, part = []; end
ctx = exp_ctx('fixed',mode,part);
cfg = rx_config();
p = ofdm_params();
fx = fixed_config();
opt = struct('bits',[6 8 10 12],'snr',[2 3 4 5 6 8 10 20],'nPackets',500, ...
    'mbps',12,'octets',100,'cfoMaxHz',200e3,'seed',2100,'cfg',cfg,'fx',fx);
sweep = struct('field',{{'cordicIter','ncoPhaseBits','ncoAmpBits','ncoTableBits'}}, ...
    'values',{{[6 8 10 12 14 16 20],[10 12 14 16 18 20 24],[4 6 8 10 12 14],[6 8 10 12 14]}}, ...
    'snr',[Inf 20],'nPackets',200,'octets',100,'cfoMaxHz',500e3,'seed',2200,'cfg',cfg,'fx',fx);
% One parameter at a time with the others long (12 input bits, 12 amplitude bits,
% 16 iterations), so that each bound shows; the short defaults would hide it.
long = fx;
long.inputBits = 12; long.ncoAmpBits = 12; long.cordicIter = 16;
sweep.fx = long;
cmp = struct('channel',{{'flat','flat','medium'}},'snr',[10 20 20],'nPackets',300, ...
    'octets',100,'cfoMaxHz',200e3,'seed',2300,'cfg',cfg,'fx',fx);
if ctx.tiny, opt.nPackets = 3; sweep.nPackets = 2; cmp.nPackets = 3; end

unit = 0; est = 0;
rows = cell(numel(opt.snr),1);
for i = 1:numel(opt.snr)
    unit = unit+1; if ~exp_mine(ctx,unit), continue; end
    t = tic;
    rows{i} = exp_trials(ctx,sprintf('bits_snr%02d',opt.snr(i)),opt,opt.nPackets, ...
        @(n) bits_row(opt,opt.snr(i),n,cfg,p,fx),100);
    est = est+toc(t)/opt.nPackets*500;
end
sw = {};
for f = 1:numel(sweep.field)
    for v = sweep.values{f}
        for s = sweep.snr
            unit = unit+1; if ~exp_mine(ctx,unit), continue; end
            f2 = long; f2.(sweep.field{f}) = v;
            spec = struct('snrDb',s,'octets',sweep.octets,'cfoMaxHz',sweep.cfoMaxHz);
            t = tic;
            r = exp_trials(ctx,sprintf('nco_%s%d_snr%g',sweep.field{f},v,s),sweep, ...
                sweep.nPackets,@(n) nco_row(spec,sweep.seed,n,cfg,p,f2),100);
            est = est+toc(t)/sweep.nPackets*200;
            sw(end+1,:) = {sweep.field{f},v,s,r}; %#ok<AGROW>
        end
    end
end
com = cell(numel(cmp.snr),1);
for i = 1:numel(cmp.snr)
    unit = unit+1; if ~exp_mine(ctx,unit), continue; end
    spec = struct('channel',cmp.channel{i},'snrDb',cmp.snr(i),'octets',cmp.octets, ...
        'cfoMaxHz',cmp.cfoMaxHz);
    t = tic;
    com{i} = exp_trials(ctx,sprintf('cmp_%s%02d',cmp.channel{i},cmp.snr(i)),cmp,cmp.nPackets, ...
        @(n) compare_row(spec,cmp.seed+i,n,cfg,p,fx),100);
    est = est+toc(t)/cmp.nPackets*300;
end
unit = unit+1;
if exp_mine(ctx,unit)
    t = tic;
    bit_exact(ctx,p);
    est = est+toc(t);
end
exp_estimate(ctx,est);
if ~isempty(ctx.part), return; end

input_bits_outputs(ctx,opt,rows);
nco_outputs(ctx,sweep,sw,p);
compare_outputs(ctx,cmp,com);
end

function row = bits_row(opt, snr, n, cfg, p, fx)
% Float: [packetError lost bitErrors cfoError]. Then per input word length:
% [packetError lost bitErrors cfoError cfoDifference saturations plateauDiffers ltfDiffers].
[y,info,truth] = exp_packet(struct('snrDb',snr,'mbps',opt.mbps,'octets',opt.octets, ...
    'cfoMaxHz',opt.cfoMaxHz),opt.seed+snr,n);
a = receiver(y,cfg,p);
row = measures(a,info,truth,p);
for B = opt.bits
    f2 = fx; f2.inputBits = B;
    b = receiver_fixed(y,cfg,p,f2);
    row = [row, measures(b,info,truth,p), difference(a.cfoTotal,b.cfoTotal), ...
        b.overflowCount, ~isequal(plateau(a),plateau(b)), ~isequal(start(a),start(b))]; %#ok<AGROW>
end
end

function m = measures(res, info, truth, p)
o = exp_outcome(res,info,p);
errors = o.bitErrors;
if o.lost, errors = 0; end
e = NaN;
if ~isempty(res.cfoTotal), e = res.cfoTotal-truth.cfoHz; end
m = [o.packetError o.lost errors e];
end

function d = difference(a, b)
d = NaN;
if ~isempty(a) && ~isempty(b), d = b-a; end
end

function v = plateau(res)
v = [res.det.plateauStart res.det.plateauEnd];
end

function v = start(res)
v = [];
if ~isempty(res.ltf), v = res.ltf.ltf1Start; end
end

function input_bits_outputs(ctx, opt, rows)
bits = 8*opt.octets;
T = table();
for k = 1:numel(opt.bits)
    for i = 1:numel(opt.snr)
        r = rows{i};
        fl = r(:,1:4);
        x = r(:,4+8*(k-1)+(1:8));
        n = size(r,1);
        ber = @(m) sum(m(:,3))/(bits*nnz(m(:,2) == 0));
        T = [T; table(opt.bits(k),opt.snr(i),n,mean(fl(:,1)),mean(x(:,1)), ...
            sum(fl(:,2)),sum(x(:,2)),sum(fl(:,3)),sum(x(:,3)),ber(fl),ber(x), ...
            rmsv(fl(:,4)),rmsv(x(:,4)),rmsv(x(:,5)),sum(x(:,6)),sum(x(:,7)),sum(x(:,8)), ...
            'VariableNames',{'inputBits','snrDb','packets','perFloat','perFixed', ...
            'lostFloat','lostFixed','bitErrorsFloat','bitErrorsFixed','berFloat','berFixed', ...
            'rmsCfoFloatHz','rmsCfoFixedHz','rmsCfoAddedHz','saturations', ...
            'plateauDiffers','ltfStartDiffers'})]; %#ok<AGROW>
    end
end
exp_write(ctx.out,'fixed_inputbits',T,opt);

f = exp_fig(16,8);
tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
fields = {'ber','per'};
for q = 1:2
    ax = nexttile(tl); ax.YScale = 'log';
    t = T(T.inputBits == opt.bits(1),:);
    y = t.([fields{q} 'Float']); y(y == 0) = NaN;
    h = plot(ax,t.snrDb,y,'k-','LineWidth',1.8);
    for k = 1:numel(opt.bits)
        t = T(T.inputBits == opt.bits(k),:);
        y = t.([fields{q} 'Fixed']); y(y == 0) = NaN;
        h(end+1) = plot(ax,t.snrDb,y,exp_style(k+1)); %#ok<AGROW>
    end
    % Error-free points of the default word length as 95 % upper bounds.
    t = T(T.inputBits == opt.fx.inputBits,:);
    if q == 1
        z = t.bitErrorsFixed == 0;
        u = exp_upper95(0*t.snrDb,bits*(t.packets-t.lostFixed));
    else
        z = t.perFixed == 0;
        u = exp_upper95(0*t.snrDb,t.packets);
    end
    plot(ax,t.snrDb(z),u(z),'kv','MarkerFaceColor','w');
    xlim(ax,[min(opt.snr) 10]);
    if q == 2, ylim(ax,[1e-3 1.2]); end
    xlabel(ax,'SNR (dB)'); ylabel(ax,upper(fields{q}));
    if q == 2
        legend(ax,h,[{'floating point'}, compose('%d bits',opt.bits)], ...
            'Location','southwest');
    end
end
exp_export(f,ctx,'fixed_ber.pdf');
end

function row = nco_row(spec, seed, n, cfg, p, fx)
[y,~,truth] = exp_packet(spec,seed,n);
res = receiver_fixed(y,cfg,p,fx);
e = NaN;
if ~isempty(res.cfoTotal), e = res.cfoTotal-truth.cfoHz; end
row = [e res.overflowCount];
end

function nco_outputs(ctx, sweep, sw, p)
T = table();
for i = 1:size(sw,1)
    [field,v,snr,r] = sw{i,:};
    e = r(~isnan(r(:,1)),1);
    switch field
        case 'cordicIter', bound = atan(2^-(v-1))*p.fs/(2*pi*64);
        case 'ncoPhaseBits', bound = p.fs/2^(v+1);
        case 'ncoTableBits', bound = p.fs/(64*2^v);
        otherwise, bound = NaN;
    end
    T = [T; table(string(field),v,snr,numel(e),rmsv(e),max(abs(e)),bound,sum(r(:,2)), ...
        'VariableNames',{'parameter','value','snrDb','packets','rmsErrorHz', ...
        'maxErrorHz','boundHz','saturations'})]; %#ok<AGROW>
end
exp_write(ctx.out,'fixed_nco',T,sweep);

f = exp_fig(16,8);
tl = tiledlayout(f,1,2,'TileSpacing','compact','Padding','compact');
fields = {'cordicIter','ncoPhaseBits'};
labels = {'CORDIC iterations','NCO phase bits'};
for q = 1:2
    ax = nexttile(tl); ax.YScale = 'log';
    t = T(T.parameter == fields{q} & isinf(T.snrDb),:);
    n = T(T.parameter == fields{q} & T.snrDb == 20,:);
    plot(ax,t.value,t.boundHz,':','LineWidth',1.3);
    plot(ax,t.value,t.maxErrorHz,'o-');
    plot(ax,t.value,t.rmsErrorHz,'s--');
    plot(ax,n.value,n.rmsErrorHz,'^-.');
    xlabel(ax,labels{q}); ylabel(ax,'CFO error (Hz)');
    if q == 1
        legend(ax,{'bound','max, no noise','RMS, no noise','RMS, 20 dB'},'Location','northeast');
    end
end
exp_export(f,ctx,'fixed_cfo_error.pdf');
end

function row = compare_row(spec, seed, n, cfg, p, fx)
% [metricDiff plateauDiffers coarseDiff ltfDiffers rhoDiff totalDiff sampleErr cpDiffers bitsDiffer]
y = exp_packet(spec,seed,n);
a = receiver(y,cfg,p);
b = receiver_fixed(y,cfg,p,fx);
row = [NaN ~isequal(plateau(a),plateau(b)) difference(a.cfoCoarse,b.cfoCoarse) ...
    ~isequal(start(a),start(b)) NaN difference(a.cfoTotal,b.cfoTotal) NaN NaN ...
    ~isequal(a.psduBits,b.psduBits)];
if numel(a.det.M) == numel(b.det.M)
    % Only where the metric matters: inside the float plateau.
    k = a.det.plateauStart:a.det.plateauEnd;
    if ~isempty(k), row(1) = max(abs(a.det.M(k)-b.det.M(k))); end
end
if ~isempty(a.ltf) && ~isempty(b.ltf) && isequal(a.ltf.d,b.ltf.d)
    row(5) = max(abs(a.ltf.rho-b.ltf.rho));
end
if ~isempty(a.yFine) && ~isempty(b.yFine)
    row(7) = sum(abs(a.yFine-b.yFine).^2)/sum(abs(a.yFine).^2);
end
if ~isempty(a.cp) && ~isempty(b.cp)
    row(8) = a.cp.offset ~= b.cp.offset;
end
end

function compare_outputs(ctx, cmp, com)
T = table();
for i = 1:numel(cmp.snr)
    r = com{i};
    n = size(r,1);
    cond = string(sprintf('%s, %d dB, %d packets',cmp.channel{i},cmp.snr(i),n));
    valid = @(c) r(~isnan(r(:,c)),c);
    add = { "STF metric on the plateau, largest difference", max(valid(1));
            "packets with another STF plateau", sum(r(:,2));
            "coarse CFO, RMS difference (Hz)", rmsv(valid(3));
            "packets with another LTF start", sum(r(:,4));
            "LTF metric, largest difference", max(valid(5));
            "total CFO, RMS difference (Hz)", rmsv(valid(6));
            "corrected samples, error power relative to signal (dB)", 10*log10(mean(valid(7)));
            "packets with another CP offset", sum(valid(8));
            "packets with other decoded bits", sum(r(:,9))};
    for k = 1:size(add,1)
        T = [T; table(add{k,1},cond,add{k,2},'VariableNames', ...
            {'quantity','condition','difference'})]; %#ok<AGROW>
    end
end
exp_write(ctx.out,'fixed_compare',T,cmp);
end

function bit_exact(ctx, p)
% Every fast integer block against its fi reference.
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'fixed','ref'));
sets = struct('inputBits',{6,12,16},'cordicIter',{8,16,20},'ncoPhaseBits',{16,24,20}, ...
    'ncoAmpBits',{8,12,14});
names = {'quantize_input','lag_corr','block_norm','detect','cordic_angle','nco_word', ...
    'nco_rotate','ltf_rho','cp_metric'};
count = zeros(numel(names),1); bad = count;
s = RandStream('mrg32k3a','Seed',2400);
len = 320;
for k = 1:numel(sets)
    fx = fixed_config();
    for f = fieldnames(sets).', fx.(f{1}) = sets(k).(f{1}); end
    B = fx.inputBits;
    yBits = B+1+fx.ncoGuardBits;
    packet = tx_packet(double(rand(s,160,1) > 0.5),12);
    for kind = 1:6
        % Floating input for the quantizer, then integers of B and yBits bits.
        xf = make_input(kind,s,len,packet,fx);
        [a,na] = fx_quantize_input(xf,fx);
        [b,nb] = ref_quantize_input(xf,fx);
        tally(1,[a; na],[b; nb]);
        x = a;
        wide = fx; wide.inputBits = yBits;
        y = fx_quantize_input(xf,wide);
        [P,E1,E2] = fx_lag_corr(x,64,16,B);
        [Q,F1,F2] = ref_lag_corr(x,64,16,B);
        tally(2,[P; E1; E2],[Q; F1; F2]);
        [a1,a2,a3] = fx_block_norm(P,E1,E2,fx.detBits);
        [b1,b2,b3] = ref_block_norm(P,E1,E2,fx.detBits);
        tally(3,[a1; a2; a3],[b1; b2; b3]);
        tally(4,fx_detect(P,E1,E2,0.3,fx),ref_detect(P,E1,E2,0.3,fx));
        for v = [P(1:40:end); sum(P); 0].'
            [a1,o1] = fx_cordic_angle(v,fx);
            [b1,o2] = ref_cordic_angle(v,fx);
            tally(5,[a1 o1],[b1 o2]);
            tally(6,[fx_nco_word(a1,16,fx) fx_nco_word(a1,64,fx)], ...
                [ref_nco_word(a1,16,fx) ref_nco_word(a1,64,fx)]);
        end
        word = round((rand(s)-0.5)*2^(fx.ncoPhaseBits-4));
        [a,na] = fx_nco_rotate(x,word,fx);
        [b,nb] = ref_nco_rotate(x,word,fx);
        tally(7,[a; na],[b; nb]);
        d = (1:40).';
        tally(8,fx_ltf_rho(y,d,p,fx),ref_ltf_rho(y,d,p,fx));
        [P1,E1,E2] = fx_cp_sums(y,3,3,p,fx);
        [u,v,w] = fx_block_norm(P1,E1,E2,fx.detBits);
        q = fx_ratio(u,v,w,fx);
        [Q1,F1,F2,qr] = ref_cp_metric(y,3,3,p,fx);
        tally(9,[P1; E1; E2; q],[Q1; F1; F2; qr]);
    end
end
fid = fopen(fullfile(ctx.out,'fixed_bitexact.txt'),'w');
closer = onCleanup(@() fclose(fid));
fprintf(fid,['Fast scaled-integer blocks against the fi reference, seed 2400.\n' ...
    'Input bits 6, 12, 16 (CORDIC 8, 16, 20; NCO phase 16, 24, 20; amplitude 8, 12, 14).\n' ...
    'Inputs: random, saturating, random signs at full scale, all -FS, packet, zero.\n\n' ...
    '%-16s %12s %12s\n'],'block','values','mismatches');
for k = 1:numel(names)
    fprintf(fid,'%-16s %12d %12d\n',names{k},count(k),bad(k));
end
fprintf(fid,'total            %12d %12d\n',sum(count),sum(bad));
fprintf('Bit-exact check: %d values, %d mismatches.\n',sum(count),sum(bad));

    function tally(i, a, b)
        count(i) = count(i)+numel(a);
        if ~isequal(size(a),size(b))
            bad(i) = bad(i)+numel(a);
        else
            bad(i) = bad(i)+nnz(double(a) ~= double(b));
        end
    end
end

function x = make_input(kind, s, len, packet, fx)
% Six kinds of input in units of the converter full scale / inputGain.
g = 1/fx.inputGain;
switch kind
    case 1, x = 0.5*g*complex(2*rand(s,len,1)-1,2*rand(s,len,1)-1);
    case 2, x = 1.6*g*complex(randn(s,len,1),randn(s,len,1));
    case 3, x = g*complex(sign(rand(s,len,1)-0.5),sign(rand(s,len,1)-0.5));
    case 4, x = -g*(1+1i)*ones(len,1);
    case 5, x = packet(1:len);
    otherwise, x = zeros(len,1);
end
end

function v = rmsv(x)
x = x(~isnan(x));
v = sqrt(mean(x.^2));
end
