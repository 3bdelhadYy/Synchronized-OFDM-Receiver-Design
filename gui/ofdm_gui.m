function fig = ofdm_gui(varargin)
%OFDM_GUI Launch the interactive IEEE 802.11a OFDM receiver GUI.
%   fig = ofdm_gui() creates and returns the uifigure handle.
%   fig = ofdm_gui('Visible', 'off') passes optional figure properties
%   (useful for automated batch checks and screenshot capture).
%
%   The GUI contains no signal processing: it calls the project contract
%   functions (simulate_link, receiver, ber_sweep, receiver_fixed, agc,
%   run_tests) and displays their outputs.

% Work from any folder by locating the project root from this file and calling setup.
guiDir = fileparts(mfilename('fullpath'));
projRoot = fileparts(guiDir);
if exist('gui_style', 'file') == 0 || exist('rx_config', 'file') == 0 || ...
        exist('ofdm_params', 'file') == 0
    setupPath = fullfile(projRoot, 'setup.m');
    if exist(setupPath, 'file') ~= 0
        run(setupPath);
    end
end

st = gui_style();
defaults = gui_params('defaults');
rateInfo = gui_params('rates');
channels = gui_params('channels');
cpModes  = gui_params('cp_modes');

% Size fits comfortably inside a 1366x768 screen with taskbar/titlebar margin.
fig = uifigure('Name', '802.11a OFDM Receiver', ...
    'Position', [20, 30, 1320, 700], ...
    'Color', st.bgLight, ...
    varargin{:});

mainGrid = uigridlayout(fig, [1, 2], 'ColumnWidth', {320, '1x'}, ...
    'Padding', [8 8 8 8], 'ColumnSpacing', 8);

% =========================================================================
% Left Control Panel (always visible, scrollable for smaller screens)
% =========================================================================
ctrlPanel = uipanel(mainGrid, 'Title', 'Simulation Controls', ...
    'FontWeight', 'bold', 'BackgroundColor', st.bgPanel, 'Scrollable', 'on');

cGrid = uigridlayout(ctrlPanel, [20, 2], ...
    'ColumnWidth', {122, '1x'}, ...
    'RowHeight', repmat({'fit'}, 1, 20), ...
    'Padding', [8 8 8 8], 'RowSpacing', 4, 'ColumnSpacing', 6);

% Row 1: Data rate
uilabel(cGrid, 'Text', 'Data rate', ...
    'Tooltip', 'IEEE 802.11a data rate, modulation, and convolutional code rate.');
ddRate = uidropdown(cGrid, 'Items', rateInfo.labels, ...
    'ItemsData', rateInfo.values, 'Value', defaults.mbps, ...
    'Tooltip', 'Choose one of the 8 standard 802.11a data rates.');

% Row 2-3: Packet length + inline error
uilabel(cGrid, 'Text', 'Packet length (B)', ...
    'Tooltip', 'PSDU length in octets (bytes), integer from 1 to 4095.');
efLen = uieditfield(cGrid, 'numeric', 'Value', defaults.lengthOctets, ...
    'Tooltip', 'PSDU payload length in octets (bytes), 1 to 4095.');
errLen = make_err_label(cGrid, st);

% Row 4: Channel
uilabel(cGrid, 'Text', 'Channel', ...
    'Tooltip', 'Multipath channel profile from channel_profiles().');
ddChan = uidropdown(cGrid, 'Items', channels, 'Value', defaults.channel, ...
    'Tooltip', 'Select flat, short, medium, long, or beyond_cp.');

% Row 5-6: SNR + no noise + inline error
uilabel(cGrid, 'Text', 'SNR (dB)', ...
    'Tooltip', 'Signal-to-noise ratio in dB (ignored when No noise is checked).');
snrBox = uigridlayout(cGrid, [1, 2], 'ColumnWidth', {'1x', 'fit'}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 4);
efSnr = uieditfield(snrBox, 'numeric', 'Value', defaults.snrDb, ...
    'Tooltip', 'SNR in dB (-20 to 80 dB).');
cbNoNoise = uicheckbox(snrBox, 'Text', 'No noise', 'Value', defaults.noNoise, ...
    'Tooltip', 'Set SNR = Inf (noiseless channel).');
errSnr = make_err_label(cGrid, st);

% Row 7-8: CFO (kHz) + inline error
uilabel(cGrid, 'Text', 'CFO (kHz)', ...
    'Tooltip', 'Carrier frequency offset applied by channel in kilohertz (kHz).');
efCfo = uieditfield(cGrid, 'numeric', 'Value', defaults.cfoKhz, ...
    'Tooltip', 'Carrier frequency offset in kHz (1 kHz = 1000 Hz).');
errCfo = make_err_label(cGrid, st);

% Row 9-10: Samples before packet + inline error
uilabel(cGrid, 'Text', 'Samples before', ...
    'Tooltip', 'Zero samples placed before the packet start (nBefore).');
efBefore = uieditfield(cGrid, 'numeric', 'Value', defaults.nBefore, ...
    'Tooltip', 'Leading zero samples before the packet (0 to 10000).');
errBefore = make_err_label(cGrid, st);

% Row 11-12: Seed + inline error
uilabel(cGrid, 'Text', 'Random seed', ...
    'Tooltip', 'Seed for reproducible payload bits and AWGN noise.');
efSeed = uieditfield(cGrid, 'numeric', 'Value', defaults.seed, ...
    'Tooltip', 'Non-negative integer RNG seed.');
errSeed = make_err_label(cGrid, st);

% Row 13: Equalizer
uilabel(cGrid, 'Text', 'Equalizer', ...
    'Tooltip', 'Frequency-domain equalizer: mmse or zf.');
ddEq = uidropdown(cGrid, 'Items', {'mmse', 'zf'}, 'Value', defaults.equalizer, ...
    'Tooltip', 'Choose Minimum Mean Square Error (mmse) or Zero-Forcing (zf).');

% Row 14: Pilot tracking
uilabel(cGrid, 'Text', 'Pilot tracking', ...
    'Tooltip', 'Enable or disable residual phase tracking using the 4 pilots.');
cbPilot = uicheckbox(cGrid, 'Text', 'Enabled', 'Value', defaults.pilotTracking, ...
    'Tooltip', 'When enabled, track_pilot_phase corrects per-symbol phase drift.');

% Row 15: CP timing mode
uilabel(cGrid, 'Text', 'CP timing', ...
    'Tooltip', 'Cyclic-prefix timing mode (cfg.cpMode): off, first, or multi.');
ddCp = uidropdown(cGrid, 'Items', cpModes, 'Value', defaults.cpMode, ...
    'Tooltip', 'off = LTF timing only; first = SIGNAL symbol; multi = SIGNAL + up to 7 DATA symbols.');

% Row 16-17: Detection threshold + inline error
uilabel(cGrid, 'Text', 'Det. threshold', ...
    'Tooltip', 'STF autocorrelation detection threshold M(d) in (0, 1].');
efThr = uieditfield(cGrid, 'numeric', 'Value', defaults.stfThreshold, ...
    'Tooltip', 'STF detection threshold (dimensionless, 0 < thr <= 1).');
errThr = make_err_label(cGrid, st);

% Row 18-19: Detection window + inline error
uilabel(cGrid, 'Text', 'Det. window (L)', ...
    'Tooltip', 'STF autocorrelation moving-sum length L in samples (1 to 160).');
efWin = uieditfield(cGrid, 'numeric', 'Value', defaults.stfL, ...
    'Tooltip', 'STF moving-sum window length in samples (default 64).');
errWin = make_err_label(cGrid, st);

% Row 20: Buttons + status line container
actionGrid = uigridlayout(cGrid, [2, 1], 'RowHeight', {'fit', 'fit'}, ...
    'Padding', [0 6 0 0], 'RowSpacing', 6);
actionGrid.Layout.Column = [1, 2];

btnRow = uigridlayout(actionGrid, [1, 3], 'ColumnWidth', {'1x', '1x', '1x'}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 6);
btnRun = uibutton(btnRow, 'Text', 'Run', ...
    'BackgroundColor', st.blue, 'FontColor', [1 1 1], 'FontWeight', 'bold', ...
    'Tooltip', 'Run simulate_link with the current settings.');
btnReset = uibutton(btnRow, 'Text', 'Reset', ...
    'Tooltip', 'Restore default simulation settings.');
btnExport = uibutton(btnRow, 'Text', 'Export', ...
    'Tooltip', 'Export plots (PDF/PNG), tables (CSV), and settings to results/gui/.');

lblStatus = uilabel(actionGrid, 'Text', 'Ready.', ...
    'WordWrap', 'on', 'FontColor', st.dark, 'FontSize', 11);

% =========================================================================
% Right Tabbed Workspace
% =========================================================================
mainTG = uitabgroup(mainGrid);

tabStages  = uitab(mainTG, 'Title', 'Stages');
tabResults = uitab(mainTG, 'Title', 'Results');
tabTests   = uitab(mainTG, 'Title', 'Tests');
tabFixed   = uitab(mainTG, 'Title', 'Float vs Fixed');
tabSweep   = uitab(mainTG, 'Title', 'BER Sweep');
tabText    = uitab(mainTG, 'Title', 'Text Message');
tabAgc     = uitab(mainTG, 'Title', 'AGC');

% Internal state shared across callbacks.
state = struct('lastOut', [], 'lastCfg', [], 'lastP', [], 'busy', false);

stagesH  = gui_plot_stages(tabStages, st);
resultsH = gui_update_results(tabResults, st);
testsH   = gui_tests_tab(tabTests, st, @set_busy, @set_status);
fixedH   = gui_compare_fixed(tabFixed, st, @get_validated_inputs, @set_busy, @set_status);
sweepH   = gui_ber_sweep(tabSweep, st, @get_validated_inputs, @set_busy, @set_status);
textH    = gui_text_message(tabText, st, @get_validated_inputs, @set_busy, @set_status);
agcH     = gui_agc_tab(tabAgc, st, @get_validated_inputs, @get_last_out, @set_busy, @set_status);

% Check simulate_link availability upfront for the main Run button.
if ~gui_params('has_func', 'simulate_link')
    msg = 'simulate_link is not available yet. Other available tabs still work.';
    stagesH.setMissing(msg);
    set_status(msg, 'warn');
else
    stagesH.clear();
end

% Wire control callbacks.
cbNoNoise.ValueChangedFcn = @(~, ~) toggle_no_noise();
btnRun.ButtonPushedFcn    = @(~, ~) run_simulation();
btnReset.ButtonPushedFcn  = @(~, ~) reset_controls();
btnExport.ButtonPushedFcn = @(~, ~) export_outputs('');

% Validate immediately when editable fields change.
liveFields = {efLen, efSnr, efCfo, efBefore, efSeed, efThr, efWin};
for k = 1:numel(liveFields)
    liveFields{k}.ValueChangedFcn = @(~, ~) validate_only();
end

% Expose structured handle API for automated headless tests.
api = struct();
api.run            = @run_simulation;
api.reset          = @reset_controls;
api.export         = @export_outputs;
api.validate       = @validate_only;
api.getInputs      = @get_validated_inputs;
api.setNoNoise     = @(flag) set_no_noise(flag);
api.mainTabGroup   = mainTG;
api.tabs           = struct('stages', tabStages, 'results', tabResults, ...
    'tests', tabTests, 'fixed', tabFixed, 'sweep', tabSweep, ...
    'text', tabText, 'agc', tabAgc);
api.controls       = struct('rate', ddRate, 'length', efLen, 'channel', ddChan, ...
    'snr', efSnr, 'noNoise', cbNoNoise, 'cfo', efCfo, 'nBefore', efBefore, ...
    'seed', efSeed, 'equalizer', ddEq, 'pilotTracking', cbPilot, ...
    'cpMode', ddCp, ...
    'stfThreshold', efThr, 'stfL', efWin, ...
    'run', btnRun, 'reset', btnReset, 'export', btnExport, 'status', lblStatus);
api.errLabels      = struct('lengthOctets', errLen, 'snrDb', errSnr, ...
    'cfoKhz', errCfo, 'nBefore', errBefore, 'seed', errSeed, ...
    'stfThreshold', errThr, 'stfL', errWin);
api.views          = struct('stages', stagesH, 'results', resultsH, ...
    'tests', testsH, 'fixed', fixedH, 'sweep', sweepH, ...
    'text', textH, 'agc', agcH);
fig.UserData = api;

% =========================================================================
% Nested helper functions
% =========================================================================
    function toggle_no_noise()
        if cbNoNoise.Value
            efSnr.Enable = 'off';
        else
            efSnr.Enable = 'on';
        end
        validate_only();
    end

    function set_no_noise(flag)
        cbNoNoise.Value = logical(flag);
        toggle_no_noise();
    end

    function raw = read_raw_inputs()
        raw = struct();
        raw.mbps          = ddRate.Value;
        raw.lengthOctets  = efLen.Value;
        raw.channel       = char(ddChan.Value);
        raw.snrDb         = efSnr.Value;
        raw.noNoise       = logical(cbNoNoise.Value);
        raw.cfoKhz        = efCfo.Value;
        raw.nBefore       = efBefore.Value;
        raw.nAfter        = 100;
        raw.seed          = efSeed.Value;
        raw.equalizer     = char(ddEq.Value);
        raw.pilotTracking = logical(cbPilot.Value);
        raw.cpMode        = char(ddCp.Value);
        raw.stfThreshold  = efThr.Value;
        raw.stfL          = efWin.Value;
    end

    function show_errors(errStruct)
        errFields = {'lengthOctets', 'snrDb', 'cfoKhz', 'nBefore', 'seed', 'stfThreshold', 'stfL'};
        errHandles = {errLen, errSnr, errCfo, errBefore, errSeed, errThr, errWin};
        for idx = 1:numel(errFields)
            txt = errStruct.(errFields{idx});
            errHandles{idx}.Text = txt;
            errHandles{idx}.Visible = matlab.lang.OnOffSwitchState(~isempty(txt));
        end
    end

    function ok = validate_only()
        v = gui_params('validate', read_raw_inputs());
        show_errors(v.errors);
        ok = v.ok;
    end

    function [ok, sim, cfg, p] = get_validated_inputs()
        v = gui_params('validate', read_raw_inputs());
        show_errors(v.errors);
        ok  = v.ok;
        sim = v.sim;
        cfg = v.cfg;
        if gui_params('has_func', 'ofdm_params')
            p = ofdm_params();
        else
            p = struct('Nfft', 64, 'Ncp', 16, 'Nsym', 80, 'preambleLen', 320, ...
                'activeSc', setdiff((-26:26).', 0), ...
                'activeBins', mod(setdiff((-26:26).', 0), 64) + 1, ...
                'dataBins', mod(setdiff((-26:26).', [-21; -7; 0; 7; 21]), 64) + 1);
        end
    end

    function out = get_last_out()
        out = state.lastOut;
    end

    function set_status(msg, kind)
        lblStatus.Text = msg;
        switch lower(char(kind))
            case 'pass', lblStatus.FontColor = st.passFg;
            case 'fail', lblStatus.FontColor = st.failFg;
            case 'warn', lblStatus.FontColor = st.warnFg;
            otherwise,   lblStatus.FontColor = st.dark;
        end
    end

    function set_busy(isBusy)
        state.busy = logical(isBusy);
        en = matlab.lang.OnOffSwitchState(~isBusy);
        btnRun.Enable    = en;
        btnReset.Enable  = en;
        btnExport.Enable = en;
        if ~isempty(testsH.buttons)
            for idx = 1:numel(testsH.buttons)
                testsH.buttons(idx).Enable = en;
            end
            if ~isBusy && ~testsH.hasRunTests
                for idx = 1:numel(testsH.buttons)
                    testsH.buttons(idx).Enable = 'off';
                end
            end
        end
        if ~isempty(fixedH.button)
            fixedH.button.Enable = en;
        end
        if ~isempty(sweepH.btnStart)
            sweepH.btnStart.Enable = en;
        end
        if ~isempty(textH.button)
            textH.button.Enable = en;
        end
        if ~isempty(agcH.button)
            agcH.button.Enable = en;
        end
    end

    function run_simulation()
        if ~gui_params('has_func', 'simulate_link')
            msg = 'simulate_link is not available yet.';
            stagesH.setMissing(msg);
            set_status(msg, 'warn');
            return;
        end

        [ok, sim, cfg, p] = get_validated_inputs();
        if ~ok
            set_status('Please fix the highlighted input error(s) before running.', 'fail');
            return;
        end

        set_busy(true);
        cleanup = onCleanup(@() set_busy(false));
        set_status('Running link simulation...', 'info');
        drawnow;

        try
            out = simulate_link(sim, cfg);
            state.lastOut = out;
            state.lastCfg = cfg;
            state.lastP   = p;

            stagesH.update(out, cfg, p);
            resultsH.update(out);

            if logical(out.res.ok) && ~logical(out.m.lost) && out.m.bitErrors == 0
                set_status(sprintf('Received OK: BER 0, EVM %.2f dB (%d Mbit/s, %s).', ...
                    out.m.evmDb, sim.mbps, sim.channel), 'pass');
            elseif logical(out.res.ok)
                set_status(sprintf('Received with %d bit error(s), BER %.3e, EVM %.2f dB.', ...
                    out.m.bitErrors, out.m.ber, out.m.evmDb), 'warn');
            else
                set_status(sprintf('Packet lost (status: %s). Check stage tabs for details.', ...
                    char(string(out.res.status))), 'fail');
            end
        catch ME
            set_status(sprintf('Simulation error: %s', ME.message), 'fail');
        end
    end

    function reset_controls()
        d = gui_params('defaults');
        ddRate.Value   = d.mbps;
        efLen.Value    = d.lengthOctets;
        ddChan.Value   = d.channel;
        efSnr.Value    = d.snrDb;
        cbNoNoise.Value = d.noNoise;
        efSnr.Enable   = 'on';
        efCfo.Value    = d.cfoKhz;
        efBefore.Value = d.nBefore;
        efSeed.Value   = d.seed;
        ddEq.Value     = d.equalizer;
        cbPilot.Value  = d.pilotTracking;
        ddCp.Value     = d.cpMode;
        efThr.Value    = d.stfThreshold;
        efWin.Value    = d.stfL;
        validate_only();
        set_status('Settings reset to defaults.', 'info');
    end

    function saved = export_outputs(outDir)
        saved = {};
        set_busy(true);
        cleanup = onCleanup(@() set_busy(false));
        set_status('Exporting figures, tables, and settings...', 'info');
        drawnow;

        try
            tabName = char(mainTG.SelectedTab.Title);
            if mainTG.SelectedTab == tabStages
                tabName = [tabName '_' char(stagesH.tabGroup.SelectedTab.Title)];
            end
            sweepRows = cell(0, 10);
            if ~isempty(sweepH.table) && ~isempty(sweepH.table.Data)
                sweepRows = sweepH.table.Data;
            end
            fixedRows = cell(0, 4);
            if ~isempty(fixedH.table) && ~isempty(fixedH.table.Data)
                fixedRows = fixedH.table.Data;
            end
            ctx = struct();
            ctx.rawInputs     = read_raw_inputs();
            ctx.activeTabName = tabName;
            ctx.resultsData   = resultsH.table.Data;
            ctx.sweepData     = sweepRows;
            ctx.fixedData     = fixedRows;

            saved = gui_export(fig, ctx, outDir);
            set_status(sprintf('Exported %d file(s) successfully.', numel(saved)), 'pass');
        catch ME
            set_status(sprintf('Export failed: %s', ME.message), 'fail');
        end
    end
end

function lbl = make_err_label(parent, st)
lbl = uilabel(parent, 'Text', '', 'FontColor', st.failFg, ...
    'FontSize', 10, 'WordWrap', 'on', 'Visible', 'off');
lbl.Layout.Column = [1, 2];
end
