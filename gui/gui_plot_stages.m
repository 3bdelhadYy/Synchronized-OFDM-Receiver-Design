function h = gui_plot_stages(parent, st)
%GUI_PLOT_STAGES Build and update the receiver-stages sub-tabs.
%   h = gui_plot_stages(parent, st) creates one sub-tab per receiver stage
%   and returns a struct containing axis handles and the update function
%   h.update(out, cfg, p) and h.setMissing(msg).

gWrap = uigridlayout(parent, [1, 1], 'Padding', [0 0 0 0]);
tg = uitabgroup(gWrap);

% 1. Received signal
tSig = uitab(tg, 'Title', 'Signal');
gSig = uigridlayout(tSig, [2, 1], 'RowHeight', {'fit', '1x'}, 'Padding', [8 8 8 8]);
lblSig = uilabel(gSig, 'Text', 'Run the simulation to inspect the received waveform.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
axSig = uiaxes(gSig);

% 2. STF metric
tStf = uitab(tg, 'Title', 'STF Metric');
gStf = uigridlayout(tStf, [2, 1], 'RowHeight', {'fit', '1x'}, 'Padding', [8 8 8 8]);
lblStf = uilabel(gStf, 'Text', 'Run the simulation to inspect the STF autocorrelation metric.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
axStf = uiaxes(gStf);

% 3. CFO
tCfo = uitab(tg, 'Title', 'CFO');
gCfo = uigridlayout(tCfo, [2, 1], 'RowHeight', {'fit', '1x'}, 'Padding', [8 8 8 8]);
lblCfo = uilabel(gCfo, 'Text', 'Run the simulation to inspect coarse and fine CFO estimates.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
axCfo = uiaxes(gCfo);

% 4. LTF correlation
tLtf = uitab(tg, 'Title', 'LTF Timing');
gLtf = uigridlayout(tLtf, [2, 1], 'RowHeight', {'fit', '1x'}, 'Padding', [8 8 8 8]);
lblLtf = uilabel(gLtf, 'Text', 'Run the simulation to inspect LTF timing correlation.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
axLtf = uiaxes(gLtf);

% 5. CP timing
tCp = uitab(tg, 'Title', 'CP Timing');
gCp = uigridlayout(tCp, [2, 1], 'RowHeight', {'fit', '1x'}, 'Padding', [8 8 8 8]);
lblCp = uilabel(gCp, 'Text', 'Run the simulation to inspect cyclic-prefix timing.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
axCp = uiaxes(gCp);

% 6. Channel estimate (magnitude & phase)
tCh = uitab(tg, 'Title', 'Channel');
gCh = uigridlayout(tCh, [3, 1], 'RowHeight', {'fit', '1x', '1x'}, ...
    'Padding', [8 8 8 8], 'RowSpacing', 6);
lblCh = uilabel(gCh, 'Text', 'Run the simulation to compare estimated and true channel response.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
axChMag = uiaxes(gCh);
axChPhs = uiaxes(gCh);

% 7. Constellations (before and after equalization)
tCon = uitab(tg, 'Title', 'Constellation');
gCon = uigridlayout(tCon, [2, 2], 'RowHeight', {'fit', '1x'}, ...
    'ColumnWidth', {'1x', '1x'}, 'Padding', [8 8 8 8], 'ColumnSpacing', 8);
lblCon = uilabel(gCon, 'Text', 'Run the simulation to view constellations before and after equalization.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
lblCon.Layout.Column = [1, 2];
axConPre = uiaxes(gCon);
axConPost = uiaxes(gCon);

% 8. Pilot phase
tPil = uitab(tg, 'Title', 'Pilot Phase');
gPil = uigridlayout(tPil, [2, 1], 'RowHeight', {'fit', '1x'}, 'Padding', [8 8 8 8]);
lblPil = uilabel(gPil, 'Text', 'Run the simulation to view tracked pilot phase per OFDM symbol.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
axPil = uiaxes(gPil);

h = struct();
h.tabGroup = tg;
h.tabs = [tSig, tStf, tCfo, tLtf, tCp, tCh, tCon, tPil];
h.tabNames = {'Signal', 'STF Metric', 'CFO', 'LTF Timing', 'CP Timing', ...
    'Channel', 'Constellation', 'Pilot Phase'};
h.axes = struct('sig', axSig, 'stf', axStf, 'cfo', axCfo, 'ltf', axLtf, ...
    'cp', axCp, 'chMag', axChMag, 'chPhs', axChPhs, ...
    'conPre', axConPre, 'conPost', axConPost, 'pilot', axPil);
h.labels = struct('sig', lblSig, 'stf', lblStf, 'cfo', lblCfo, 'ltf', lblLtf, ...
    'cp', lblCp, 'ch', lblCh, 'con', lblCon, 'pilot', lblPil);

h.update     = @(out, cfg, p) update_all(h, out, cfg, p, st);
h.setMissing = @(msg) set_missing(h, msg, st);
h.clear      = @() set_missing(h, 'Run the simulation to populate receiver stages.', st);
end

function set_missing(h, msg, st)
axNames = fieldnames(h.axes);
for k = 1:numel(axNames)
    ax = h.axes.(axNames{k});
    cla(ax);
    reset_ax_notice(ax, msg, st);
end
lblNames = fieldnames(h.labels);
for k = 1:numel(lblNames)
    lbl = h.labels.(lblNames{k});
    lbl.Text = msg;
    lbl.FontColor = st.muted;
end
end

function reset_ax_notice(ax, msg, st)
cla(ax, 'reset');
ax.XTick = [];
ax.YTick = [];
ax.Box = 'on';
text(ax, 0.5, 0.5, msg, 'Units', 'normalized', ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
    'Color', st.muted, 'FontSize', 12, 'Interpreter', 'none');
end

function update_all(h, out, cfg, p, st)
if isempty(out) || ~isstruct(out)
    set_missing(h, 'No simulation output available.', st);
    return;
end
res = out.res;
truth = out.truth;
statusStr = safe_str(res, 'status', 'unknown');

plot_signal(h.axes.sig, h.labels.sig, out, res, truth, p, statusStr, st);
plot_stf(h.axes.stf, h.labels.stf, res, cfg, statusStr, st);
plot_cfo(h.axes.cfo, h.labels.cfo, res, truth, statusStr, st);
plot_ltf(h.axes.ltf, h.labels.ltf, res, truth, cfg, statusStr, st);
plot_cp(h.axes.cp, h.labels.cp, res, cfg, statusStr, st);
plot_channel(h.axes.chMag, h.axes.chPhs, h.labels.ch, res, truth, cfg, p, statusStr, st);
plot_constellation(h.axes.conPre, h.axes.conPost, h.labels.con, res, p, statusStr, st);
plot_pilot(h.axes.pilot, h.labels.pilot, res, cfg, statusStr, st);
end

function plot_signal(ax, lbl, out, res, truth, p, statusStr, st)
cla(ax, 'reset');
y = out.y;
if isempty(y)
    lbl.Text = 'No received signal available.';
    reset_ax_notice(ax, lbl.Text, st);
    return;
end
n = (1:numel(y)).';
mag = abs(y);
plot(ax, n, mag, 'Color', st.blue, 'LineWidth', 0.9, ...
    'DisplayName', '|y[n]|');
hold(ax, 'on');
yMax = max([mag; eps]) * 1.15;

if isfield(truth, 'packetStart') && ~isempty(truth.packetStart)
    xline(ax, truth.packetStart, '--', 'Color', st.dark, 'LineWidth', 1.3, ...
        'DisplayName', sprintf('True start (%d)', truth.packetStart));
end

% Shade detected packet span when STF detection succeeded.
if isfield(res, 'det') && isstruct(res.det) && isfield(res.det, 'found') && res.det.found
    detStart = res.det.plateauStart;
    if isfield(res, 'ltf') && isstruct(res.ltf) && ...
            isfield(res.ltf, 'ltf1Start') && ~isempty(res.ltf.ltf1Start)
        detStart = res.ltf.ltf1Start - 192;
    end
    detEnd = numel(y);
    if isfield(res, 'dataStart') && ~isempty(res.dataStart) && ...
            isfield(res, 'signal') && isstruct(res.signal) && ...
            isfield(res.signal, 'Nsym') && ~isempty(res.signal.Nsym)
        detEnd = min(numel(y), res.dataStart + res.signal.Nsym * p.Nsym - 1);
    elseif ~isempty(res.det.plateauEnd)
        detEnd = min(numel(y), res.det.plateauEnd + cfg_hint_len(p));
    end
    patch(ax, [detStart detEnd detEnd detStart], [0 0 yMax yMax], ...
        st.skyBlue, 'FaceAlpha', 0.22, 'EdgeColor', st.teal, ...
        'LineStyle', '-', 'LineWidth', 1.0, 'DisplayName', 'Detected packet');
    lbl.Text = sprintf(['Received signal (%d samples). Detected start: sample %d; ' ...
        'true start: sample %d; status: %s.'], ...
        numel(y), detStart, truth.packetStart, statusStr);
    lbl.FontColor = st.dark;
else
    lbl.Text = sprintf(['Received signal (%d samples). Packet NOT detected ' ...
        '(status: %s). True start: sample %d.'], ...
        numel(y), statusStr, truth.packetStart);
    lbl.FontColor = st.failFg;
end

ylim(ax, [0, yMax]);
xlim(ax, [1, numel(y)]);
grid(ax, 'on');
xlabel(ax, 'Sample index n');
ylabel(ax, 'Magnitude |y[n]|');
title(ax, 'Received Signal Magnitude with Detected Packet');
legend(ax, 'Location', 'northeast');
hold(ax, 'off');
end

function len = cfg_hint_len(p)
if isstruct(p) && isfield(p, 'preambleLen')
    len = p.preambleLen;
else
    len = 320;
end
end

function plot_stf(ax, lbl, res, cfg, statusStr, st)
cla(ax, 'reset');
if ~isfield(res, 'det') || ~isstruct(res.det) || ...
        ~isfield(res.det, 'M') || isempty(res.det.M)
    lbl.Text = sprintf('STF metric not available (status: %s).', statusStr);
    lbl.FontColor = st.muted;
    reset_ax_notice(ax, lbl.Text, st);
    return;
end
det = res.det;
d = (1:numel(det.M)).';
plot(ax, d, det.M, 'Color', st.blue, 'LineWidth', 1.1, ...
    'DisplayName', 'STF metric M(d)');
hold(ax, 'on');

yline(ax, cfg.stfThreshold, '--', 'Color', st.orange, 'LineWidth', 1.5, ...
    'DisplayName', sprintf('Threshold (%.2f)', cfg.stfThreshold));

if det.found && ~isempty(det.plateauStart) && ~isempty(det.plateauEnd)
    patch(ax, [det.plateauStart det.plateauEnd det.plateauEnd det.plateauStart], ...
        [0 0 1.08 1.08], st.skyBlue, 'FaceAlpha', 0.28, ...
        'EdgeColor', st.blue, 'LineStyle', ':', 'LineWidth', 1.0, ...
        'DisplayName', sprintf('Plateau [%d..%d]', det.plateauStart, det.plateauEnd));
    if isfield(det, 'cfoIdx') && ~isempty(det.cfoIdx)
        plot(ax, det.cfoIdx, det.M(det.cfoIdx), '.', 'Color', st.vermilion, ...
            'MarkerSize', 9, 'DisplayName', 'Coarse CFO window');
    end
    lbl.Text = sprintf('STF plateau detected at d = %d..%d (length %d samples, threshold %.2f).', ...
        det.plateauStart, det.plateauEnd, det.plateauEnd - det.plateauStart + 1, cfg.stfThreshold);
    lbl.FontColor = st.dark;
else
    lbl.Text = sprintf('No STF plateau met threshold %.2f for %d samples (status: %s).', ...
        cfg.stfThreshold, cfg.stfMinRun, statusStr);
    lbl.FontColor = st.failFg;
end

ylim(ax, [0, 1.08]);
xlim(ax, [1, max(2, numel(det.M))]);
grid(ax, 'on');
xlabel(ax, 'Window start index d');
ylabel(ax, 'Metric M(d)');
title(ax, 'STF Autocorrelation Metric (Schmidl-Cox)');
legend(ax, 'Location', 'northeast');
hold(ax, 'off');
end

function plot_cfo(ax, lbl, res, truth, statusStr, st)
cla(ax, 'reset');
cCoarse = safe_scalar(res, 'cfoCoarse');
cFine   = safe_scalar(res, 'cfoFine');
cTotal  = safe_scalar(res, 'cfoTotal');
cTrue   = safe_scalar(truth, 'cfoHz');

if ~isfinite(cCoarse) && ~isfinite(cFine) && ~isfinite(cTotal)
    lbl.Text = sprintf('CFO estimation not reached (status: %s).', statusStr);
    lbl.FontColor = st.muted;
    reset_ax_notice(ax, lbl.Text, st);
    return;
end

valsHz = [cTrue, cCoarse, cFine, cTotal];
valsKhz = valsHz / 1e3;
valsPlot = valsKhz;
valsPlot(~isfinite(valsPlot)) = 0;

cats = categorical({'True CFO', 'Coarse CFO', 'Fine CFO', 'Total Est.'}, ...
    {'True CFO', 'Coarse CFO', 'Fine CFO', 'Total Est.'});
b = bar(ax, cats, valsPlot, 0.55);
b.FaceColor = 'flat';
b.CData = [st.dark; st.blue; st.teal; st.orange];
hold(ax, 'on');
yline(ax, 0, '-', 'Color', st.muted, 'LineWidth', 0.8);

% Annotate bars with exact Hz/kHz values (or N/A when unreached).
ySpan = max(1, max(abs(valsPlot)) * 0.25);
for k = 1:numel(valsHz)
    if isfinite(valsHz(k))
        txt = sprintf('%.2f kHz\n(%.0f Hz)', valsKhz(k), valsHz(k));
    else
        txt = 'N/A';
    end
    yPos = valsPlot(k);
    if yPos >= 0
        va = 'bottom';
        yPos = yPos + ySpan * 0.08;
    else
        va = 'top';
        yPos = yPos - ySpan * 0.08;
    end
    text(ax, k, yPos, txt, 'HorizontalAlignment', 'center', ...
        'VerticalAlignment', va, 'FontSize', 10, 'Color', st.dark);
end

lim = max(1, max(abs(valsPlot)) * 1.38);
ylim(ax, [-lim, lim]);
grid(ax, 'on');
ylabel(ax, 'Frequency offset (kHz)');
title(ax, 'Coarse, Fine, and Total CFO Comparison');
hold(ax, 'off');

if isfinite(cTotal) && isfinite(cTrue)
    errHz = cTotal - cTrue;
    lbl.Text = sprintf(['True: %.1f Hz | Coarse: %.1f Hz | Fine: %.1f Hz | ' ...
        'Total: %.1f Hz | Error: %+.1f Hz.'], ...
        cTrue, cCoarse, cFine, cTotal, errHz);
    lbl.FontColor = st.dark;
else
    lbl.Text = sprintf('Coarse CFO: %.1f Hz | Fine CFO: not reached (status: %s).', ...
        cCoarse, statusStr);
    lbl.FontColor = st.failFg;
end
end

function plot_ltf(ax, lbl, res, truth, cfg, statusStr, st)
cla(ax, 'reset');
if ~isfield(res, 'ltf') || ~isstruct(res.ltf) || ...
        ~isfield(res.ltf, 'rho') || isempty(res.ltf.rho)
    lbl.Text = sprintf('LTF timing correlation not reached (status: %s).', statusStr);
    lbl.FontColor = st.muted;
    reset_ax_notice(ax, lbl.Text, st);
    return;
end
ltf = res.ltf;
plot(ax, ltf.d, ltf.rho, 'Color', st.blue, 'LineWidth', 1.1, ...
    'DisplayName', 'Normalized \rho(d)');
hold(ax, 'on');

yline(ax, cfg.ltfThreshold, '--', 'Color', st.orange, 'LineWidth', 1.4, ...
    'DisplayName', sprintf('Threshold (%.2f)', cfg.ltfThreshold));

if ~isempty(ltf.ltf1Start)
    p1 = nearest_val(ltf.d, ltf.rho, ltf.ltf1Start);
    plot(ax, ltf.ltf1Start, p1, '^', 'Color', st.vermilion, ...
        'MarkerFaceColor', st.vermilion, 'MarkerSize', 9, ...
        'DisplayName', sprintf('LTF1 est. (%d)', ltf.ltf1Start));
    xline(ax, ltf.ltf1Start, ':', 'Color', st.vermilion, 'HandleVisibility', 'off');
end
if ~isempty(ltf.ltf2Start)
    p2 = nearest_val(ltf.d, ltf.rho, ltf.ltf2Start);
    plot(ax, ltf.ltf2Start, p2, 's', 'Color', st.teal, ...
        'MarkerFaceColor', st.teal, 'MarkerSize', 8, ...
        'DisplayName', sprintf('LTF2 est. (%d)', ltf.ltf2Start));
    xline(ax, ltf.ltf2Start, ':', 'Color', st.teal, 'HandleVisibility', 'off');
end
if isfield(truth, 'ltf1Start') && ~isempty(truth.ltf1Start)
    xline(ax, truth.ltf1Start, '--', 'Color', st.dark, 'LineWidth', 1.1, ...
        'DisplayName', sprintf('True LTF1 (%d)', truth.ltf1Start));
end

ylim(ax, [0, 1.12]);
dMin = min(ltf.d);
dMax = max(ltf.d);
if dMin == dMax
    xlim(ax, [dMin - 1, dMax + 1]);
else
    xlim(ax, [dMin, dMax]);
end
grid(ax, 'on');
xlabel(ax, 'Candidate sample index d');
ylabel(ax, 'Normalized correlation \rho(d)');
title(ax, sprintf('LTF Cross-Correlation (method: %s)', cfg.ltfMethod));
% The LTF2 peak is near the right edge, so keep the legend on the left.
legend(ax, 'Location', 'northwest');
hold(ax, 'off');

if ltf.found
    lbl.Text = sprintf(['LTF found: ltf1Start = %d (true %d, err %+d), ' ...
        'ltf2Start = %d (spacing %d samples).'], ...
        ltf.ltf1Start, truth.ltf1Start, ltf.ltf1Start - truth.ltf1Start, ...
        ltf.ltf2Start, ltf.secondPeakOffset);
    lbl.FontColor = st.dark;
else
    lbl.Text = sprintf('LTF correlation below threshold %.2f (status: %s).', ...
        cfg.ltfThreshold, statusStr);
    lbl.FontColor = st.failFg;
end
end

function val = nearest_val(d, rho, idx)
pos = find(d == idx, 1);
if isempty(pos)
    [~, pos] = min(abs(d - idx));
end
val = rho(pos);
end

function plot_cp(ax, lbl, res, cfg, statusStr, st)
cla(ax, 'reset');
if ~isfield(res, 'cp') || ~isstruct(res.cp) || ...
        ~isfield(res.cp, 'metric') || isempty(res.cp.metric)
    if isfield(cfg, 'cpMode') && strcmpi(cfg.cpMode, 'off')
        msg = 'CP timing disabled (cpMode = ''off''). Using LTF timing only (offset 0).';
    else
        msg = sprintf('CP timing not reached (status: %s).', statusStr);
    end
    lbl.Text = msg;
    lbl.FontColor = st.muted;
    reset_ax_notice(ax, msg, st);
    return;
end
cp = res.cp;
bar(ax, cp.offsets, cp.metric, 0.6, 'FaceColor', st.skyBlue, ...
    'EdgeColor', st.blue, 'DisplayName', 'CP metric');
hold(ax, 'on');
selPos = find(cp.offsets == cp.offset, 1);
if ~isempty(selPos)
    plot(ax, cp.offset, cp.metric(selPos), 'v', 'Color', st.vermilion, ...
        'MarkerFaceColor', st.vermilion, 'MarkerSize', 10, ...
        'DisplayName', sprintf('Chosen offset (%+d)', cp.offset));
end
ylim(ax, [0, 1.12]);
xticks(ax, cp.offsets);
grid(ax, 'on');
xlabel(ax, 'Sample offset relative to nominal start');
ylabel(ax, 'CP correlation metric');
title(ax, 'Cyclic Prefix (CP) Timing Refinement');
legend(ax, 'Location', 'northeast');
hold(ax, 'off');

lbl.Text = sprintf('CP offset: %+d samples | symStart: %d | symbols used: %d | valid: %s.', ...
    cp.offset, cp.symStart, cp.nUsed, string(logical(cp.valid)));
lbl.FontColor = st.dark;
end

function plot_channel(axMag, axPhs, lbl, res, truth, cfg, p, statusStr, st)
cla(axMag, 'reset');
cla(axPhs, 'reset');
if ~isfield(res, 'H') || isempty(res.H)
    msg = sprintf('Channel estimate not reached (status: %s).', statusStr);
    lbl.Text = msg;
    lbl.FontColor = st.muted;
    reset_ax_notice(axMag, msg, st);
    reset_ax_notice(axPhs, msg, st);
    return;
end

sc = p.activeSc(:);
bins = p.activeBins(:);
Hest = res.H(bins);

% Split negative and positive subcarriers so DC (k = 0) is not bridged.
negMask = sc < 0;
posMask = sc > 0;

magEstDb = 20 * log10(max(abs(Hest), 1e-6));
phsEst   = unwrap_split(sc, angle(Hest));

plot(axMag, sc(negMask), magEstDb(negMask), 'o-', 'Color', st.blue, ...
    'LineWidth', 1.3, 'MarkerSize', 4, 'DisplayName', 'Estimated |H|');
hold(axMag, 'on');
plot(axMag, sc(posMask), magEstDb(posMask), 'o-', 'Color', st.blue, ...
    'LineWidth', 1.3, 'MarkerSize', 4, 'HandleVisibility', 'off');

plot(axPhs, sc(negMask), phsEst(negMask), 'o-', 'Color', st.blue, ...
    'LineWidth', 1.3, 'MarkerSize', 4, 'DisplayName', 'Estimated \angleH');
hold(axPhs, 'on');
plot(axPhs, sc(posMask), phsEst(posMask), 'o-', 'Color', st.blue, ...
    'LineWidth', 1.3, 'MarkerSize', 4, 'HandleVisibility', 'off');

if isfield(truth, 'h') && ~isempty(truth.h)
    % Convert true impulse response to frequency domain for display only.
    HtrueFull = fft(truth.h(:), p.Nfft);
    HtrueFull = HtrueFull(:);
    Htrue = HtrueFull(bins);
    magTrueDb = 20 * log10(max(abs(Htrue), 1e-6));

    % Align true phase to the receiver's FFT window (including back-off).
    if isfield(truth, 'ltf1Start') && ~isempty(truth.ltf1Start) && ...
            isfield(res, 'ltf') && isstruct(res.ltf) && ...
            isfield(res.ltf, 'ltf1Start') && ~isempty(res.ltf.ltf1Start)
        dShift = double(truth.ltf1Start) - (double(res.ltf.ltf1Start) - double(cfg.backoff));
        HtrueAligned = Htrue .* exp(-1i * 2 * pi * sc * dShift / p.Nfft);
        phsLegend = sprintf('True \\angleH (aligned d = %+g)', dShift);
    else
        dShift = NaN;
        HtrueAligned = Htrue;
        phsLegend = 'True \angleH';
    end
    phsTrue = unwrap_split(sc, angle(HtrueAligned));

    plot(axMag, sc(negMask), magTrueDb(negMask), '--', 'Color', st.dark, ...
        'LineWidth', 1.5, 'DisplayName', 'True |H|');
    plot(axMag, sc(posMask), magTrueDb(posMask), '--', 'Color', st.dark, ...
        'LineWidth', 1.5, 'HandleVisibility', 'off');

    plot(axPhs, sc(negMask), phsTrue(negMask), '--', 'Color', st.dark, ...
        'LineWidth', 1.5, 'DisplayName', phsLegend);
    plot(axPhs, sc(posMask), phsTrue(posMask), '--', 'Color', st.dark, ...
        'LineWidth', 1.5, 'HandleVisibility', 'off');
else
    dShift = NaN;
end

grid(axMag, 'on');
xlim(axMag, [-27, 27]);
ylabel(axMag, 'Magnitude (dB)');
title(axMag, 'Channel Frequency Response Magnitude');
legend(axMag, 'Location', 'best');
hold(axMag, 'off');

grid(axPhs, 'on');
xlim(axPhs, [-27, 27]);
xlabel(axPhs, 'Subcarrier index k');
ylabel(axPhs, 'Phase (rad)');
title(axPhs, 'Channel Frequency Response Phase');
legend(axPhs, 'Location', 'best');
hold(axPhs, 'off');

if isfinite(dShift)
    lbl.Text = sprintf(['Active subcarriers k = -26..26 (excluding DC). ' ...
        'True phase shifted by exp(-j 2%s k d / 64) with d = %+g (back-off = %d).'], ...
        char(960), dShift, cfg.backoff);
else
    lbl.Text = sprintf('Active subcarriers k = -26..26 (excluding DC). Back-off = %d sample(s).', ...
        cfg.backoff);
end
lbl.FontColor = st.dark;
end

function ph = unwrap_split(sc, rawAngle)
ph = nan(size(rawAngle));
negMask = sc < 0;
posMask = sc > 0;
ph(negMask) = unwrap(rawAngle(negMask));
ph(posMask) = unwrap(rawAngle(posMask));
end

function plot_constellation(axPre, axPost, lbl, res, p, statusStr, st)
cla(axPre, 'reset');
cla(axPost, 'reset');

hasPre  = isfield(res, 'Yraw') && ~isempty(res.Yraw);
hasPost = isfield(res, 'Xeq')  && ~isempty(res.Xeq);

if ~hasPre && ~hasPost
    msg = sprintf('Constellation data not reached (status: %s).', statusStr);
    lbl.Text = msg;
    lbl.FontColor = st.muted;
    reset_ax_notice(axPre, msg, st);
    reset_ax_notice(axPost, msg, st);
    return;
end

if hasPre
    pts = res.Yraw(p.dataBins, :);
    pts = pts(:);
    plot(axPre, real(pts), imag(pts), '.', 'Color', st.orange, 'MarkerSize', 8);
    lim = max(1.5, max(abs([real(pts); imag(pts)])) * 1.15);
    xlim(axPre, [-lim, lim]);
    ylim(axPre, [-lim, lim]);
    axis(axPre, 'equal');
    xline(axPre, 0, ':', 'Color', st.muted);
    yline(axPre, 0, ':', 'Color', st.muted);
    grid(axPre, 'on');
    xlabel(axPre, 'In-phase (I)');
    ylabel(axPre, 'Quadrature (Q)');
    title(axPre, 'Before Equalization (Yraw)');
else
    reset_ax_notice(axPre, 'Yraw unavailable.', st);
end

if hasPost
    pts = res.Xeq(p.dataBins, :);
    pts = pts(:);
    plot(axPost, real(pts), imag(pts), '.', 'Color', st.blue, 'MarkerSize', 8);
    lim = max(1.5, max(abs([real(pts); imag(pts)])) * 1.15);
    xlim(axPost, [-lim, lim]);
    ylim(axPost, [-lim, lim]);
    axis(axPost, 'equal');
    xline(axPost, 0, ':', 'Color', st.muted);
    yline(axPost, 0, ':', 'Color', st.muted);
    grid(axPost, 'on');
    xlabel(axPost, 'In-phase (I)');
    ylabel(axPost, 'Quadrature (Q)');
    title(axPost, 'After Equalization & Tracking (Xeq)');
else
    reset_ax_notice(axPost, 'Xeq unavailable.', st);
end

nSym = 0;
if hasPost
    nSym = size(res.Xeq, 2);
elseif hasPre
    nSym = size(res.Yraw, 2);
end
lbl.Text = sprintf('Showing 48 data subcarriers across %d OFDM data symbol(s) (status: %s).', ...
    nSym, statusStr);
lbl.FontColor = st.dark;
end

function plot_pilot(ax, lbl, res, cfg, statusStr, st)
cla(ax, 'reset');
if ~isfield(res, 'phi') || isempty(res.phi)
    lbl.Text = sprintf('Pilot phase not reached (status: %s).', statusStr);
    lbl.FontColor = st.muted;
    reset_ax_notice(ax, lbl.Text, st);
    return;
end
phiDeg = res.phi(:).' * (180 / pi);
symIdx = 1:numel(phiDeg);
plot(ax, symIdx, phiDeg, 'o-', 'Color', st.teal, 'LineWidth', 1.4, ...
    'MarkerFaceColor', st.teal, 'MarkerSize', 5, 'DisplayName', 'Tracked phase');
hold(ax, 'on');
yline(ax, 0, '--', 'Color', st.muted, 'HandleVisibility', 'off');
grid(ax, 'on');
xlim(ax, [1, max(2, numel(symIdx))]);
xlabel(ax, 'Data OFDM symbol index');
ylabel(ax, 'Residual phase \phi (deg)');
title(ax, 'Pilot Phase Tracking per Symbol');
legend(ax, 'Location', 'best');
hold(ax, 'off');

if cfg.pilotTracking
    lbl.Text = sprintf('Pilot tracking ON across %d symbols (range %.1f to %.1f deg).', ...
        numel(phiDeg), min(phiDeg), max(phiDeg));
else
    lbl.Text = sprintf('Pilot tracking OFF (corrections held at 0 deg across %d symbols).', ...
        numel(phiDeg));
end
lbl.FontColor = st.dark;
end

function s = safe_str(st, field, defaultVal)
if isstruct(st) && isfield(st, field) && ~isempty(st.(field))
    s = char(string(st.(field)));
else
    s = defaultVal;
end
end

function v = safe_scalar(st, field)
if isstruct(st) && isfield(st, field) && ~isempty(st.(field)) && ...
        isnumeric(st.(field)) && isscalar(st.(field))
    v = double(st.(field));
else
    v = NaN;
end
end
