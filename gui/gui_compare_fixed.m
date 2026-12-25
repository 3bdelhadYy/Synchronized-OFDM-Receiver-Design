function h = gui_compare_fixed(parent, st, getInputsFcn, setBusyFcn, setStatusFcn)
%GUI_COMPARE_FIXED Build the Float vs Fixed-Point comparison tab.
%   h = gui_compare_fixed(parent, st, getInputsFcn, setBusyFcn, setStatusFcn)
%   dynamically builds edit fields from all scalar numeric fields of
%   fixed_config() and plots CFO error (Hz), timing error (samples), and
%   EVM (dB) on three separate axes.

g = uigridlayout(parent, [3, 1], 'RowHeight', {'fit', 'fit', '1x'}, ...
    'Padding', [10 10 10 10], 'RowSpacing', 8);

hasFixed = gui_params('has_func', 'fixed_config') && ...
           gui_params('has_func', 'receiver_fixed') && ...
           gui_params('has_func', 'simulate_link');

h = struct();
h.available  = hasFixed;
h.lastData   = cell(0, 4);
h.lastCols   = {'Metric', 'Floating-Point', 'Fixed-Point', 'Difference (Fixed - Float)'};
h.fieldNames = {};

if ~hasFixed
    lbl = uilabel(g, 'Text', ...
        ['Fixed-point receiver is not available yet ' ...
         '(missing fixed_config, receiver_fixed, or simulate_link).'], ...
        'FontSize', 13, 'FontColor', st.muted, 'WordWrap', 'on', ...
        'HorizontalAlignment', 'center');
    lbl.Layout.Row = 2;
    h.notice = lbl;
    h.button = [];
    h.table  = [];
    h.axes   = struct('cfo', [], 'timing', [], 'evm', []);
    h.fields = struct();
    h.run    = @() setStatusFcn('Fixed-point receiver is not available yet.', 'warn');
    return;
end

fxDef = fixed_config();
allNames = fieldnames(fxDef);
numNames = {};
for k = 1:numel(allNames)
    val = fxDef.(allNames{k});
    if isnumeric(val) && isscalar(val) && isfinite(val)
        numNames{end + 1} = allNames{k}; %#ok<AGROW>
    end
end

ctrlWrap = uigridlayout(g, [1, 2], 'ColumnWidth', {'1x', 172}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 8);

fieldsPanel = uipanel(ctrlWrap, 'Title', 'Fixed-point parameters (from fixed_config())', ...
    'BackgroundColor', st.bgPanel, 'Scrollable', 'on');

nCols = 6;
nFields = numel(numNames);
nRows = max(1, ceil(nFields / nCols));
fGrid = uigridlayout(fieldsPanel, [2 * nRows, nCols], ...
    'ColumnWidth', repmat({'1x'}, 1, nCols), ...
    'RowHeight', repmat({'fit'}, 1, 2 * nRows), ...
    'Padding', [6 4 6 4], 'RowSpacing', 2, 'ColumnSpacing', 6);

fields = struct();
isIntField = struct();
for k = 1:nFields
    fn = numNames{k};
    val = double(fxDef.(fn));
    rBlock = ceil(k / nCols);
    cIdx = mod(k - 1, nCols) + 1;

    lbl = uilabel(fGrid, 'Text', fn, 'FontSize', 10, ...
        'Tooltip', sprintf('fixed_config().%s (default %g)', fn, val));
    lbl.Layout.Row = 2 * rBlock - 1;
    lbl.Layout.Column = cIdx;

    isInt = (val == floor(val)) && ...
        (~isempty(regexp(fn, '(Bits|Iter|Log2)$', 'once')));
    isIntField.(fn) = isInt;
    if isInt
        ef = uieditfield(fGrid, 'numeric', 'Value', val, ...
            'Limits', [1 64], 'RoundFractionalValues', 'on', ...
            'Tooltip', sprintf('Integer parameter fx.%s (default %g)', fn, val));
    else
        ef = uieditfield(fGrid, 'numeric', 'Value', val, ...
            'Tooltip', sprintf('Numeric parameter fx.%s (default %g)', fn, val));
    end
    ef.Layout.Row = 2 * rBlock;
    ef.Layout.Column = cIdx;
    fields.(fn) = ef;
end

btnRun = uibutton(ctrlWrap, 'Text', 'Compare Float vs Fixed', ...
    'BackgroundColor', st.blue, 'FontColor', [1 1 1], 'FontWeight', 'bold', ...
    'Tooltip', 'Run the same received signal through both float and fixed receivers.');

lblNotice = uilabel(g, 'Text', ...
    'Adjust fixed_config() parameters above and click Compare Float vs Fixed.', ...
    'FontColor', st.muted, 'WordWrap', 'on');

bodyGrid = uigridlayout(g, [2, 1], 'RowHeight', {'0.95x', '1.05x'}, ...
    'Padding', [0 0 0 0], 'RowSpacing', 8);

tbl = uitable(bodyGrid, ...
    'ColumnName', h.lastCols, ...
    'ColumnWidth', {'2x', '1x', '1x', '1x'}, ...
    'ColumnEditable', [false false false false], ...
    'RowName', {}, ...
    'Data', cell(0, 4));

axGrid = uigridlayout(bodyGrid, [1, 3], 'ColumnWidth', {'1x', '1x', '1x'}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 8);

axCfo = uiaxes(axGrid);
title(axCfo, 'CFO Error (Hz)');
ylabel(axCfo, 'Hz');
axCfo.Box = 'on';

axTim = uiaxes(axGrid);
title(axTim, 'Timing Error (samples)');
ylabel(axTim, 'Samples');
axTim.Box = 'on';

axEvm = uiaxes(axGrid);
title(axEvm, 'EVM (dB)');
ylabel(axEvm, 'dB');
axEvm.Box = 'on';

h.notice     = lblNotice;
h.button     = btnRun;
h.table      = tbl;
h.axes       = struct('cfo', axCfo, 'timing', axTim, 'evm', axEvm);
h.fields     = fields;
h.fieldNames = numNames;
h.isIntField = isIntField;
h.run        = @() run_compare(h, st, getInputsFcn, setBusyFcn, setStatusFcn);

btnRun.ButtonPushedFcn = @(~, ~) h.run();
end

function run_compare(h, st, getInputsFcn, setBusyFcn, setStatusFcn)
if ~gui_params('has_func', 'fixed_config') || ...
        ~gui_params('has_func', 'receiver_fixed') || ...
        ~gui_params('has_func', 'simulate_link')
    h.notice.Text = 'Fixed-point receiver is not available yet.';
    h.notice.FontColor = st.failFg;
    return;
end

[ok, sim, cfg, p] = getInputsFcn();
if ~ok
    h.notice.Text = 'Fix invalid settings in the left panel first.';
    h.notice.FontColor = st.failFg;
    return;
end

setBusyFcn(true);
cleanup = onCleanup(@() setBusyFcn(false));
setStatusFcn('Comparing floating-point vs fixed-point receiver...', 'info');
drawnow;

try
    out = simulate_link(sim, cfg);
    fx = fixed_config();
    for k = 1:numel(h.fieldNames)
        fn = h.fieldNames{k};
        val = h.fields.(fn).Value;
        if h.isIntField.(fn)
            val = round(val);
        end
        fx.(fn) = val;
    end

    resFx = receiver_fixed(out.y, cfg, p, fx);

    fl  = extract_metrics(out.res, out.truth, out.info, p);
    fxm = extract_metrics(resFx, out.truth, out.info, p);

    ovf = NaN;
    if isfield(resFx, 'overflowCount') && ~isempty(resFx.overflowCount)
        ovf = resFx.overflowCount;
    end

    rows = {
        'Status', char(string(fl.status)), char(string(fxm.status)), '-';
        'CFO error (Hz)', fmt_num(fl.cfoErrHz, '%.1f'), fmt_num(fxm.cfoErrHz, '%.1f'), fmt_diff(fxm.cfoErrHz - fl.cfoErrHz, '%+.1f');
        'Timing error (samples)', fmt_num(fl.timingErr, '%+.0f'), fmt_num(fxm.timingErr, '%+.0f'), fmt_diff(fxm.timingErr - fl.timingErr, '%+.0f');
        'EVM (dB)', fmt_num(fl.evmDb, '%.2f'), fmt_num(fxm.evmDb, '%.2f'), fmt_diff(fxm.evmDb - fl.evmDb, '%+.2f');
        'BER', fmt_num(fl.ber, '%.3e'), fmt_num(fxm.ber, '%.3e'), fmt_diff(fxm.ber - fl.ber, '%+.3e');
        'Overflow count', '0 (float)', fmt_num(ovf, '%d'), '-'
    };

    h.table.Data = rows;
    h.lastData = rows;

    % Plot each metric on its own axis so units are never mixed.
    plot_pair_bar(h.axes.cfo, fl.cfoErrHz, fxm.cfoErrHz, 'CFO Error (Hz)', 'Error (Hz)', '%.0f', st);
    plot_pair_bar(h.axes.timing, fl.timingErr, fxm.timingErr, 'Timing Error (samples)', 'Samples', '%+.0f', st);
    plot_pair_bar(h.axes.evm, fl.evmDb, fxm.evmDb, 'EVM (dB)', 'EVM (dB)', '%.2f', st);

    msg = sprintf('Comparison complete: Float=%s (EVM %s dB), Fixed=%s (EVM %s dB, overflows=%s).', ...
        fl.status, fmt_num(fl.evmDb, '%.2f'), fxm.status, fmt_num(fxm.evmDb, '%.2f'), fmt_num(ovf, '%d'));
    h.notice.Text = msg;
    h.notice.FontColor = st.dark;
    setStatusFcn(msg, 'pass');
catch ME
    msg = sprintf('Fixed-point comparison failed: %s', ME.message);
    h.notice.Text = msg;
    h.notice.FontColor = st.failFg;
    setStatusFcn(msg, 'fail');
end
end

function plot_pair_bar(ax, vFl, vFx, ttl, yLbl, fmt, st)
cla(ax, 'reset');
vals = [vFl, vFx];
plotVals = vals;
plotVals(~isfinite(plotVals)) = 0;

cats = categorical({'Float', 'Fixed'}, {'Float', 'Fixed'});
b = bar(ax, cats, plotVals, 0.55);
b.FaceColor = 'flat';
b.CData = [st.blue; st.vermilion];
hold(ax, 'on');
yline(ax, 0, '-', 'Color', st.muted, 'LineWidth', 0.8);

finiteVals = vals(isfinite(vals));
if isempty(finiteVals)
    yLo = -1;
    yHi = 1;
else
    lo = min([0, finiteVals]);
    hi = max([0, finiteVals]);
    span = max(hi - lo, max(abs(finiteVals)) * 0.25);
    if span == 0
        span = 1;
    end
    yLo = lo - 0.22 * span * (lo < 0);
    yHi = hi + 0.25 * span;
    if yHi <= yLo
        yHi = yLo + 1;
    end
end
ylim(ax, [yLo, yHi]);

pad = 0.04 * (yHi - yLo);
for k = 1:2
    if isfinite(vals(k))
        txt = sprintf(fmt, vals(k));
    else
        txt = 'N/A';
    end
    if plotVals(k) >= 0
        text(ax, k, plotVals(k) + pad, txt, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'bottom', 'FontSize', 9, 'Color', st.dark);
    else
        text(ax, k, plotVals(k) - pad, txt, 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', 'top', 'FontSize', 9, 'Color', st.dark);
    end
end

grid(ax, 'on');
ylabel(ax, yLbl);
title(ax, ttl);
hold(ax, 'off');
end

function m = extract_metrics(res, truth, info, p)
m = struct('status', 'unknown', 'cfoErrHz', NaN, 'timingErr', NaN, ...
    'evmDb', NaN, 'ber', NaN);
if isfield(res, 'status') && ~isempty(res.status)
    m.status = char(string(res.status));
end
if isfield(res, 'cfoTotal') && ~isempty(res.cfoTotal) && isfinite(res.cfoTotal)
    m.cfoErrHz = double(res.cfoTotal) - double(truth.cfoHz);
end
if isfield(res, 'ltf') && isstruct(res.ltf) && ...
        isfield(res.ltf, 'ltf1Start') && ~isempty(res.ltf.ltf1Start)
    m.timingErr = double(res.ltf.ltf1Start) - double(truth.ltf1Start);
end
if isfield(res, 'psduBits') && ~isempty(res.psduBits) && ...
        numel(res.psduBits) == numel(info.psduBits)
    m.ber = mean(res.psduBits(:) ~= info.psduBits(:));
end
if isfield(res, 'Xeq') && ~isempty(res.Xeq) && ...
        isfield(res, 'g') && ~isempty(res.g) && ...
        isfield(info, 'dataSyms') && ~isempty(info.dataSyms) && ...
        size(res.Xeq, 2) == size(info.dataSyms, 2)
    % Match simulate_link / CONTRACTS_SYS.md by removing equalizer bias g.
    err = res.Xeq(p.dataBins, :) ./ res.g(p.dataBins) - info.dataSyms;
    m.evmDb = 10 * log10(mean(abs(err(:)).^2));
end
end

function s = fmt_num(v, fmt)
if isempty(v) || ~isfinite(v)
    s = 'N/A';
else
    s = sprintf(fmt, v);
end
end

function s = fmt_diff(v, fmt)
if isempty(v) || ~isfinite(v)
    s = 'N/A';
else
    s = sprintf(fmt, v);
end
end
