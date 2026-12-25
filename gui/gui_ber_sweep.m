function h = gui_ber_sweep(parent, st, getInputsFcn, setBusyFcn, setStatusFcn)
%GUI_BER_SWEEP Build the BER/PER Sweep tab with live semilog plotting and Cancel.
%   h = gui_ber_sweep(parent, st, getInputsFcn, setBusyFcn, setStatusFcn)
%   calls ber_sweep(sim, snrList, cfg, opts, progressFcn), plots BER (received
%   packets only) and PER (lost packets included) side by side, and draws
%   zero-error points as 95% upper bounds with distinct offsets per rate.
%   Points measured with few packets are drawn with hollow markers.

g = uigridlayout(parent, [3, 1], 'RowHeight', {'fit', '1.35x', '0.85x'}, ...
    'Padding', [10 10 10 10], 'RowSpacing', 6);

hasSweep = gui_params('has_func', 'ber_sweep');

h = struct();
h.available = hasSweep;
h.cancelled = false;
h.lastData  = cell(0, 10);
h.lastCols  = {'Rate', 'SNR (dB)', 'Bits', 'Errors', 'BER', ...
    'BER 95% UB', 'Packets', 'Lost', 'PER', 'PER 95% UB'};

if ~hasSweep
    lbl = uilabel(g, 'Text', ...
        'BER sweep is not available yet (missing ber_sweep function).', ...
        'FontSize', 13, 'FontColor', st.muted, 'WordWrap', 'on', ...
        'HorizontalAlignment', 'center');
    lbl.Layout.Row = 2;
    h.notice = lbl;
    h.btnStart = [];
    h.btnCancel = [];
    h.axes = [];
    h.axBer = [];
    h.axPer = [];
    h.table = [];
    h.rateList = [];
    h.start = @() setStatusFcn('BER sweep is not available yet.', 'warn');
    h.cancel = @() [];
    return;
end

rateInfo = gui_params('rates');

ctrlGrid = uigridlayout(g, [1, 3], 'ColumnWidth', {'1.85x', '2.35x', 'fit'}, ...
    'RowHeight', {188}, 'Padding', [0 0 0 0], 'ColumnSpacing', 10);

% Rate multi-select list.
ratePanel = uigridlayout(ctrlGrid, [2, 1], 'RowHeight', {'fit', '1x'}, ...
    'Padding', [0 0 0 0], 'RowSpacing', 2);
uilabel(ratePanel, 'Text', 'Rates (Ctrl/Shift-click for several):', ...
    'FontWeight', 'bold');
lbRates = uilistbox(ratePanel, 'Items', rateInfo.labels, ...
    'ItemsData', rateInfo.values, 'Multiselect', 'on', ...
    'Value', 12, 'Tooltip', 'Select one or more 802.11a data rates.');
lbRates.Layout.Row = 2;

% Numeric sweep parameters.
numGrid = uigridlayout(ctrlGrid, [4, 5], ...
    'ColumnWidth', {'1x', '1x', '1x', '1x', '1x'}, ...
    'RowHeight', {'fit', 'fit', 'fit', 'fit'}, 'Padding', [0 0 0 0], ...
    'ColumnSpacing', 6);
uilabel(numGrid, 'Text', 'Start (dB)');
uilabel(numGrid, 'Text', 'Step (dB)');
uilabel(numGrid, 'Text', 'Stop (dB)');
uilabel(numGrid, 'Text', 'Min bit errors');
uilabel(numGrid, 'Text', 'Max packets');

efStart = uieditfield(numGrid, 'numeric', 'Value', 0, 'Tooltip', 'Starting SNR in dB.');
efStep  = uieditfield(numGrid, 'numeric', 'Value', 2, 'Tooltip', 'SNR step size in dB (> 0).');
efStop  = uieditfield(numGrid, 'numeric', 'Value', 20, 'Tooltip', 'Ending SNR in dB.');
efMinErr = uieditfield(numGrid, 'numeric', 'Value', 5000, 'Limits', [1 1e6], ...
    'RoundFractionalValues', 'on', 'Tooltip', 'Stop an SNR point once this many coded bit errors occur.');
efMaxPkt = uieditfield(numGrid, 'numeric', 'Value', 200, 'Limits', [1 1e6], ...
    'RoundFractionalValues', 'on', 'Tooltip', 'Maximum packets simulated per SNR point.');

lblProgress = uilabel(numGrid, 'Text', 'Choose rates and an SNR range, then click Start Sweep.', ...
    'FontColor', st.muted, 'WordWrap', 'on');
lblProgress.Layout.Row = 3;
lblProgress.Layout.Column = [1, 5];

% A burst of coded bit errors can satisfy "Min bit errors" within a few packets.
minSolidPackets = 20;
lblCaption = uilabel(numGrid, 'Text', sprintf( ...
    ['BER counts received packets only; PER also includes lost packets. ' ...
     'Hollow marker: fewer than %d packets. %s: no errors, plotted at the ' ...
     '95%% upper bound (offset per rate).'], minSolidPackets, char(9661)), ...
    'FontColor', st.muted, 'FontSize', 10, 'WordWrap', 'on');
lblCaption.Layout.Row = 4;
lblCaption.Layout.Column = [1, 5];

% Buttons.
btnGrid = uigridlayout(ctrlGrid, [3, 1], 'RowHeight', {44, 44, '1x'}, ...
    'Padding', [0 0 0 0], 'RowSpacing', 6);
btnStart = uibutton(btnGrid, 'Text', 'Start Sweep', ...
    'BackgroundColor', st.blue, 'FontColor', [1 1 1], 'FontWeight', 'bold', ...
    'Tooltip', 'Run BER/PER sweep for the selected rates and SNR range.');
btnCancel = uibutton(btnGrid, 'Text', 'Cancel', 'Enable', 'off', ...
    'Tooltip', 'Cancel immediately after the current packet.');

axGrid = uigridlayout(g, [1, 2], 'ColumnWidth', {'1x', '1x'}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 8);

axBer = uiaxes(axGrid);
axBer.YScale = 'log';
grid(axBer, 'on');
xlabel(axBer, 'SNR (dB)');
ylabel(axBer, 'Bit Error Rate (BER)');
title(axBer, 'BER (received packets only)');

axPer = uiaxes(axGrid);
axPer.YScale = 'log';
grid(axPer, 'on');
xlabel(axPer, 'SNR (dB)');
ylabel(axPer, 'Packet Error Rate (PER)');
title(axPer, 'PER (lost packets included)');

tbl = uitable(g, ...
    'ColumnName', h.lastCols, ...
    'ColumnWidth', 'auto', ...
    'ColumnEditable', false(1, 10), ...
    'RowName', {}, ...
    'Data', cell(0, 10));

h.notice    = lblProgress;
h.btnStart  = btnStart;
h.btnCancel = btnCancel;
h.axes      = axBer;
h.axBer     = axBer;
h.axPer     = axPer;
h.table     = tbl;
h.rateList  = lbRates;
h.fields    = struct('snrStart', efStart, 'snrStep', efStep, 'snrStop', efStop, ...
    'minErrors', efMinErr, 'maxPackets', efMaxPkt);

% Throttle live redraws to at most ~4 Hz while still checking Cancel every packet.
state = struct('cancelRequested', false, 'resultsByRate', struct([]), ...
    'lastTblRows', {{}}, 'lastDrawTic', [], 'drawCount', 0, 'minDrawPeriod', 0.25);

btnStart.ButtonPushedFcn  = @(~, ~) start_sweep();
btnCancel.ButtonPushedFcn = @(~, ~) request_cancel();
h.start        = @() start_sweep();
h.cancel       = @() request_cancel();
h.getDrawCount = @get_draw_count;

    function n = get_draw_count()
        % Nested function reads live state (an anonymous function snapshots structs).
        n = state.drawCount;
    end

    function request_cancel()
        state.cancelRequested = true;
        btnCancel.Enable = 'off';
        lblProgress.Text = 'Cancellation requested... stopping immediately.';
        lblProgress.FontColor = st.warnFg;
        setStatusFcn('Cancelling BER sweep...', 'warn');
    end

    function start_sweep()
        if ~gui_params('has_func', 'ber_sweep')
            lblProgress.Text = 'BER sweep is not available yet.';
            lblProgress.FontColor = st.failFg;
            return;
        end
        [ok, sim, cfg, ~] = getInputsFcn();
        if ~ok
            lblProgress.Text = 'Fix invalid settings in the left panel first.';
            lblProgress.FontColor = st.failFg;
            return;
        end
        rates = lbRates.Value;
        if isempty(rates)
            lblProgress.Text = 'Select at least one data rate.';
            lblProgress.FontColor = st.failFg;
            return;
        end
        s0 = efStart.Value;
        ds = efStep.Value;
        s1 = efStop.Value;
        if ~(isfinite(s0) && isfinite(ds) && isfinite(s1) && ds > 0 && s1 >= s0)
            lblProgress.Text = 'Invalid SNR range: require step > 0 and stop >= start.';
            lblProgress.FontColor = st.failFg;
            return;
        end
        snrList = (s0:ds:s1).';
        opts = struct('minErrors', round(efMinErr.Value), ...
            'maxPackets', round(efMaxPkt.Value), 'seed', sim.seed);

        state.cancelRequested = false;
        state.resultsByRate = struct('mbps', {}, 'b', {});
        state.lastDrawTic = tic;
        state.drawCount = 0;
        setBusyFcn(true);
        btnCancel.Enable = 'on';
        cleanup = onCleanup(@() finish_ui());

        reset_sweep_axes(axBer, 'BER (received packets only)', 'Bit Error Rate (BER)');
        reset_sweep_axes(axPer, 'PER (lost packets included)', 'Packet Error Rate (PER)');

        try
            for rIdx = 1:numel(rates)
                if state.cancelRequested
                    break;
                end
                mbps = rates(rIdx);
                simR = sim;
                simR.mbps = mbps;
                lblProgress.Text = sprintf('Running %d Mbit/s (%d of %d)...', ...
                    mbps, rIdx, numel(rates));
                lblProgress.FontColor = st.dark;
                setStatusFcn(lblProgress.Text, 'info');
                drawnow;

                state.resultsByRate(rIdx).mbps = mbps;
                state.resultsByRate(rIdx).b = [];

                progFcn = @(b, k, nPkt) on_progress(rIdx, mbps, b, k, nPkt, numel(snrList), ds);
                bOut = ber_sweep(simR, snrList, cfg, opts, progFcn);
                state.resultsByRate(rIdx).b = bOut;
                refresh_plot_and_table(ds);

                if (isfield(bOut, 'cancelled') && logical(bOut.cancelled)) || state.cancelRequested
                    state.cancelRequested = true;
                    break;
                end
            end

            if state.cancelRequested
                msg = 'BER/PER sweep cancelled by user.';
                lblProgress.Text = msg;
                lblProgress.FontColor = st.warnFg;
                setStatusFcn(msg, 'warn');
            else
                msg = sprintf('Sweep complete (%d rate(s), %d SNR points).', ...
                    numel(rates), numel(snrList));
                lblProgress.Text = msg;
                lblProgress.FontColor = st.passFg;
                setStatusFcn(msg, 'pass');
            end
        catch ME
            msg = sprintf('BER sweep failed: %s', ME.message);
            lblProgress.Text = msg;
            lblProgress.FontColor = st.failFg;
            setStatusFcn(msg, 'fail');
        end
    end

    function cancel = on_progress(rIdx, mbps, b, k, nPkt, nSnr, snrStep)
        state.resultsByRate(rIdx).b = b;
        doRedraw = isempty(state.lastDrawTic) || toc(state.lastDrawTic) >= state.minDrawPeriod;
        if doRedraw
            refresh_plot_and_table(snrStep);
            lblProgress.Text = sprintf('%d Mbit/s | SNR point %d / %d | %d packet(s)', ...
                mbps, k, nSnr, nPkt);
            state.drawCount = state.drawCount + 1;
            % Flush queued UI callbacks immediately (including Cancel).
            drawnow;
            % Start cooldown after drawnow finishes so redraws stay <= 4 Hz.
            state.lastDrawTic = tic;
        else
            % Service Cancel callback without forcing a full graphics redraw.
            drawnow('limitrate');
        end
        cancel = state.cancelRequested;
    end

    function refresh_plot_and_table(snrStep)
        cla(axBer, 'reset');
        cla(axPer, 'reset');
        hold(axBer, 'on');
        hold(axPer, 'on');
        rows = cell(0, 10);
        hasZero = [false, false];   % [BER, PER]
        hasFew  = [false, false];
        berPosVals = [];
        perPosVals = [];

        nRates = numel(state.resultsByRate);
        if nRates > 1
            % Small symmetric horizontal offset keeps overlapping 0-error markers legible.
            span = min(0.7, 0.35 * max(snrStep, 0.5));
            ubOffsets = linspace(-span / 2, span / 2, nRates);
        else
            ubOffsets = 0;
        end

        for idx = 1:nRates
            entry = state.resultsByRate(idx);
            b = entry.b;
            if isempty(b) || ~isfield(b, 'snrDb') || isempty(b.snrDb)
                continue;
            end
            valid = b.nPackets > 0;
            if ~any(valid)
                continue;
            end
            snr  = b.snrDb(valid);
            ber  = b.ber(valid);
            ub   = b.berUpper95(valid);
            nErr = b.nErrors(valid);
            nBit = b.nBits(valid);
            nPkt = b.nPackets(valid);
            nLst = b.nLost(valid);
            nPE  = b.nPacketErrors(valid);
            per  = b.per(valid);
            perU = b.perUpper95(valid);

            cIdx = mod(idx - 1, size(st.seriesColors, 1)) + 1;
            col = st.seriesColors(cIdx, :);
            % Only fillable markers, so hollow and solid differ for every rate.
            markers = {'o', 's', '^', 'd', 'p', 'h', '>', '<'};
            mkr = markers{mod(idx - 1, numel(markers)) + 1};
            ls  = st.seriesLines{mod(idx - 1, numel(st.seriesLines)) + 1};
            dx  = ubOffsets(idx);
            few = nPkt < minSolidPackets;
            add_legend_entry(axBer, [ls mkr], col, col, sprintf('%d Mbit/s', entry.mbps));
            add_legend_entry(axPer, [ls mkr], col, col, sprintf('%d Mbit/s', entry.mbps));

            % BER: measured (>0) vs 0-error 95% upper bound (received packets only).
            nzBer = (nErr > 0) & isfinite(ber) & (ber > 0);
            zBer  = (nErr == 0) & (nBit > 0) & isfinite(ub) & (ub > 0);
            if any(nzBer)
                plot(axBer, snr(nzBer), ber(nzBer), ls, 'Color', col, ...
                    'LineWidth', 1.6, 'HandleVisibility', 'off');
                draw_points(axBer, snr(nzBer), ber(nzBer), few(nzBer), mkr, col, 6);
                hasFew(1) = hasFew(1) || any(few(nzBer));
                berPosVals = [berPosVals; ber(nzBer)]; %#ok<AGROW>
            end
            if any(zBer)
                draw_points(axBer, snr(zBer) + dx, ub(zBer), few(zBer), 'v', col, 8);
                hasZero(1) = true;
                hasFew(1) = hasFew(1) || any(few(zBer));
                berPosVals = [berPosVals; ub(zBer)]; %#ok<AGROW>
            end

            % PER: measured (>0) vs 0-error 95% upper bound (lost packets included).
            nTotPE = nLst + nPE;
            nzPer = (nTotPE > 0) & isfinite(per) & (per > 0);
            zPer  = (nTotPE == 0) & (nPkt > 0) & isfinite(perU) & (perU > 0);
            if any(nzPer)
                plot(axPer, snr(nzPer), per(nzPer), ls, 'Color', col, ...
                    'LineWidth', 1.6, 'HandleVisibility', 'off');
                draw_points(axPer, snr(nzPer), per(nzPer), few(nzPer), mkr, col, 6);
                hasFew(2) = hasFew(2) || any(few(nzPer));
                perPosVals = [perPosVals; per(nzPer)]; %#ok<AGROW>
            end
            if any(zPer)
                draw_points(axPer, snr(zPer) + dx, perU(zPer), few(zPer), 'v', col, 8);
                hasZero(2) = true;
                hasFew(2) = hasFew(2) || any(few(zPer));
                perPosVals = [perPosVals; perU(zPer)]; %#ok<AGROW>
            end

            for rowIdx = 1:numel(snr)
                rows(end + 1, :) = { ...
                    entry.mbps, ...
                    snr(rowIdx), ...
                    nBit(rowIdx), ...
                    nErr(rowIdx), ...
                    sprintf('%.3e', ber(rowIdx)), ...
                    sprintf('%.3e', ub(rowIdx)), ...
                    nPkt(rowIdx), ...
                    nLst(rowIdx), ...
                    sprintf('%.3e', per(rowIdx)), ...
                    sprintf('%.3e', perU(rowIdx))}; %#ok<AGROW>
            end
        end

        axList = [axBer, axPer];
        for a = 1:2
            if hasZero(a)
                add_legend_entry(axList(a), 'v', st.muted, st.muted, '0 errors (95% UB)');
            end
            if hasFew(a)
                add_legend_entry(axList(a), 'o', st.muted, [1 1 1], ...
                    sprintf('hollow: < %d packets', minSolidPackets));
            end
        end

        finalize_sweep_axis(axBer, berPosVals, 'BER (received packets only)', ...
            'Bit Error Rate (BER)');
        finalize_sweep_axis(axPer, perPosVals, 'PER (lost packets included)', ...
            'Packet Error Rate (PER)');

        tbl.Data = rows;
        state.lastTblRows = rows;
    end

    function finish_ui()
        btnCancel.Enable = 'off';
        setBusyFcn(false);
    end
end

function draw_points(ax, x, y, hollow, marker, col, sz)
% Markers only: filled with the series colour, or white inside when hollow.
faces = {col, [1 1 1]};
groups = {~hollow, hollow};
for k = 1:2
    if any(groups{k})
        plot(ax, x(groups{k}), y(groups{k}), marker, 'LineStyle', 'none', ...
            'Color', col, 'MarkerFaceColor', faces{k}, 'MarkerSize', sz, ...
            'LineWidth', 1.6, 'HandleVisibility', 'off');
    end
end
end

function add_legend_entry(ax, lineSpec, col, faceCol, name)
% Invisible point that only supplies a legend line.
plot(ax, NaN, NaN, lineSpec, 'Color', col, 'MarkerFaceColor', faceCol, ...
    'LineWidth', 1.6, 'MarkerSize', 6, 'DisplayName', name);
end

function reset_sweep_axes(ax, ttl, yLbl)
cla(ax, 'reset');
ax.YScale = 'log';
grid(ax, 'on');
xlabel(ax, 'SNR (dB)');
ylabel(ax, yLbl);
title(ax, ttl);
end

function finalize_sweep_axis(ax, posVals, ttl, yLbl)
ax.YScale = 'log';
set_log_ylim(ax, posVals);
grid(ax, 'on');
xlabel(ax, 'SNR (dB)');
ylabel(ax, yLbl);
title(ax, ttl);
if ~isempty(ax.Children)
    legend(ax, 'Location', 'best');
end
hold(ax, 'off');
end

function set_log_ylim(ax, posVals)
% Add vertical headroom in log space so zero-error triangles are never clipped.
posVals = posVals(isfinite(posVals) & posVals > 0);
if isempty(posVals)
    return;
end
yLo = 10^(floor(log10(min(posVals))) - 0.35);
yHi = 10^(ceil(log10(max(posVals))) + 0.15);
if yLo < yHi
    ylim(ax, [yLo, yHi]);
end
end
