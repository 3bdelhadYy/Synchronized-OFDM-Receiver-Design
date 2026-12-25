function h = gui_agc_tab(parent, st, getInputsFcn, getLastOutFcn, setBusyFcn, setStatusFcn)
%GUI_AGC_TAB Build the Automatic Gain Control (AGC) tab.
%   h = gui_agc_tab(parent, st, getInputsFcn, getLastOutFcn, setBusyFcn, setStatusFcn)
%   checks for agc_config and agc. If missing, displays a clear notice.

g = uigridlayout(parent, [3, 1], 'RowHeight', {'fit', 'fit', '1x'}, ...
    'Padding', [10 10 10 10], 'RowSpacing', 8);

hasAgc = gui_params('has_func', 'agc_config') && gui_params('has_func', 'agc');

h = struct();
h.available = hasAgc;

if ~hasAgc
    lbl = uilabel(g, 'Text', ...
        'AGC is not available yet (missing agc_config or agc function).', ...
        'FontSize', 13, 'FontColor', st.muted, 'WordWrap', 'on', ...
        'HorizontalAlignment', 'center');
    lbl.Layout.Row = 2;
    h.notice = lbl;
    h.button = [];
    h.fields = struct();
    h.axAmp  = [];
    h.axGain = [];
    h.run    = @() setStatusFcn('AGC is not available yet.', 'warn');
    return;
end

agcDef = agc_config();
fNames = fieldnames(agcDef);
numNames = {};
for k = 1:numel(fNames)
    val = agcDef.(fNames{k});
    if isnumeric(val) && isscalar(val)
        numNames{end + 1} = fNames{k}; %#ok<AGROW>
    end
end

ctrlWrap = uigridlayout(g, [1, 2], 'ColumnWidth', {'1x', 172}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 8);

fieldsPanel = uipanel(ctrlWrap, 'Title', 'AGC parameters (from agc_config())', ...
    'BackgroundColor', st.bgPanel, 'Scrollable', 'on');

% Names above values in several rows, as on the Float vs Fixed tab.
nCols = 6;
nRows = max(1, ceil(numel(numNames) / nCols));
fGrid = uigridlayout(fieldsPanel, [2 * nRows, nCols], ...
    'ColumnWidth', repmat({'1x'}, 1, nCols), ...
    'RowHeight', repmat({'fit'}, 1, 2 * nRows), ...
    'Padding', [6 4 6 4], 'RowSpacing', 2, 'ColumnSpacing', 6);

fields = struct();
for k = 1:numel(numNames)
    fn = numNames{k};
    rBlock = ceil(k / nCols);
    cIdx = mod(k - 1, nCols) + 1;

    lbl = uilabel(fGrid, 'Text', fn, 'FontSize', 10, ...
        'Tooltip', sprintf('AGC config parameter "%s".', fn));
    lbl.Layout.Row = 2 * rBlock - 1;
    lbl.Layout.Column = cIdx;

    ef = uieditfield(fGrid, 'numeric', 'Value', double(agcDef.(fn)), ...
        'Tooltip', sprintf('Value for agcCfg.%s', fn));
    ef.Layout.Row = 2 * rBlock;
    ef.Layout.Column = cIdx;
    fields.(fn) = ef;
end
if isempty(numNames)
    uilabel(fGrid, 'Text', '(no scalar numeric fields in agc_config)', ...
        'FontColor', st.muted);
end

btnRun = uibutton(ctrlWrap, 'Text', 'Run AGC', ...
    'BackgroundColor', st.blue, 'FontColor', [1 1 1], 'FontWeight', 'bold', ...
    'Tooltip', 'Apply agc(x, agcCfg) to the last received signal (or run simulate_link).');

lblNotice = uilabel(g, 'Text', ...
    'Click Run AGC to inspect input vs output amplitude and applied gain.', ...
    'FontColor', st.muted, 'WordWrap', 'on');

axGrid = uigridlayout(g, [2, 1], 'RowHeight', {'1x', '1x'}, ...
    'Padding', [0 0 0 0], 'RowSpacing', 8);
axAmp  = uiaxes(axGrid);
axGain = uiaxes(axGrid);
title(axAmp, 'AGC Input vs Output Magnitude');
title(axGain, 'AGC Applied Gain (dB)');

h.notice = lblNotice;
h.button = btnRun;
h.fields = fields;
h.axAmp  = axAmp;
h.axGain = axGain;
h.run    = @() run_agc(h, st, getInputsFcn, getLastOutFcn, setBusyFcn, setStatusFcn);

btnRun.ButtonPushedFcn = @(~, ~) h.run();
end

function run_agc(h, st, getInputsFcn, getLastOutFcn, setBusyFcn, setStatusFcn)
if ~gui_params('has_func', 'agc_config') || ~gui_params('has_func', 'agc')
    h.notice.Text = 'AGC is not available yet.';
    h.notice.FontColor = st.failFg;
    return;
end

setBusyFcn(true);
cleanup = onCleanup(@() setBusyFcn(false));
setStatusFcn('Running AGC...', 'info');
drawnow;

try
    out = getLastOutFcn();
    if isempty(out) || ~isfield(out, 'y') || isempty(out.y)
        if ~gui_params('has_func', 'simulate_link')
            h.notice.Text = 'No signal available and simulate_link is not available yet.';
            h.notice.FontColor = st.failFg;
            setStatusFcn(h.notice.Text, 'fail');
            return;
        end
        [ok, sim, cfg, ~] = getInputsFcn();
        if ~ok
            h.notice.Text = 'Fix invalid settings in the left panel first.';
            h.notice.FontColor = st.failFg;
            return;
        end
        out = simulate_link(sim, cfg);
    end

    agcCfg = agc_config();
    fNames = fieldnames(h.fields);
    for k = 1:numel(fNames)
        fn = fNames{k};
        agcCfg.(fn) = h.fields.(fn).Value;
    end

    x = out.y;
    [yAgc, gainDb] = agc(x, agcCfg);

    n = (1:numel(x)).';
    cla(h.axAmp, 'reset');
    plot(h.axAmp, n, abs(x), 'Color', st.orange, 'LineWidth', 0.9, 'DisplayName', '|Input|');
    hold(h.axAmp, 'on');
    plot(h.axAmp, (1:numel(yAgc)).', abs(yAgc), 'Color', st.blue, 'LineWidth', 0.9, ...
        'DisplayName', '|AGC output|');
    grid(h.axAmp, 'on');
    xlim(h.axAmp, [1, max([numel(x), numel(yAgc), 2])]);
    ylabel(h.axAmp, 'Magnitude');
    title(h.axAmp, 'AGC Input vs Output Magnitude');
    legend(h.axAmp, 'Location', 'best');
    hold(h.axAmp, 'off');

    cla(h.axGain, 'reset');
    if isscalar(gainDb)
        plot(h.axGain, [1, max(2, numel(yAgc))], [gainDb, gainDb], ...
            'Color', st.teal, 'LineWidth', 1.6, 'DisplayName', 'Gain (dB)');
        gainSummary = sprintf('constant gain %.2f dB', gainDb);
    else
        plot(h.axGain, (1:numel(gainDb)).', gainDb(:), ...
            'Color', st.teal, 'LineWidth', 1.2, 'DisplayName', 'Gain (dB)');
        gainSummary = sprintf('gain %.2f to %.2f dB (final %.2f dB)', ...
            min(gainDb), max(gainDb), gainDb(end));
    end
    grid(h.axGain, 'on');
    xlim(h.axGain, [1, max([numel(gainDb), 2])]);
    xlabel(h.axGain, 'Sample index n');
    ylabel(h.axGain, 'Gain (dB)');
    title(h.axGain, 'AGC Applied Gain (dB)');
    legend(h.axGain, 'Location', 'best');

    inRms  = sqrt(mean(abs(x(:)).^2));
    outRms = sqrt(mean(abs(yAgc(:)).^2));
    msg = sprintf('AGC complete: input RMS %.4g, output RMS %.4g, %s.', ...
        inRms, outRms, gainSummary);
    h.notice.Text = msg;
    h.notice.FontColor = st.dark;
    setStatusFcn(msg, 'pass');
catch ME
    msg = sprintf('AGC failed: %s', ME.message);
    h.notice.Text = msg;
    h.notice.FontColor = st.failFg;
    setStatusFcn(msg, 'fail');
end
end
