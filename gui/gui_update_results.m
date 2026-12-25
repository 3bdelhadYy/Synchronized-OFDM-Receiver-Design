function h = gui_update_results(parent, st)
%GUI_UPDATE_RESULTS Build and update the Results summary table tab.
%   h = gui_update_results(parent, st) returns handles plus h.update(out)
%   and h.clear(). Pass/fail uses explicit words and colour-blind-safe tints.

g = uigridlayout(parent, [3, 1], 'RowHeight', {'fit', '1x', 'fit'}, ...
    'Padding', [10 10 10 10], 'RowSpacing', 8);

banner = uilabel(g, 'Text', 'Run the simulation to see true vs estimated results.', ...
    'FontSize', 13, 'FontWeight', 'bold', 'FontColor', st.muted, 'WordWrap', 'on');

tbl = uitable(g, ...
    'ColumnName', {'Metric', 'True', 'Estimate', 'Error', 'Status'}, ...
    'ColumnWidth', {'1x', '1x', '1x', '1x', '1x'}, ...
    'ColumnEditable', [false false false false false], ...
    'RowName', {}, ...
    'Data', cell(0, 5));

note = uilabel(g, 'Text', ...
    ['Display pass criteria: Detection = found; |CFO error| <= 3.1 kHz ' ...
     '(1% of 312.5 kHz subcarrier spacing); |Timing error| <= 1 sample; ' ...
     'SIGNAL matches rate & length; BER = 0 errors (packet received). ' ...
     'EVM shows the 802.11a Table 90 transmitter limit as a reference only (never FAIL).'], ...
    'FontColor', st.muted, 'FontSize', 10, 'WordWrap', 'on');

h = struct();
h.banner = banner;
h.table  = tbl;
h.note   = note;
h.update = @(out) populate(h, out, st);
h.clear  = @() clear_view(h, st);
end

function clear_view(h, st)
removeStyle(h.table);
h.table.Data = cell(0, 5);
h.banner.Text = 'Run the simulation to see true vs estimated results.';
h.banner.FontColor = st.muted;
end

function populate(h, out, st)
removeStyle(h.table);
if isempty(out) || ~isstruct(out)
    clear_view(h, st);
    return;
end

res   = out.res;
truth = out.truth;
info  = out.info;
m     = out.m;
sim   = out.sim;

rows = cell(6, 5);
styles = cell(6, 1);

% 1. Detection
detTrue = 'Present';
if logical(m.detected)
    detEst = 'Detected';
    detErr = 'None';
    detStatus = 'PASS';
    styles{1} = st.stylePass;
else
    detEst = 'Not detected';
    detErr = 'Missed packet';
    detStatus = 'FAIL';
    styles{1} = st.styleFail;
end
rows(1, :) = {'Detection', detTrue, detEst, detErr, detStatus};

% 2. CFO (1% of the 312.5 kHz subcarrier spacing = 3.125 kHz, shown as 3.1 kHz)
cfoLimitHz = 3125;
cfoTrue = truth.cfoHz;
cfoEst  = safe_num(res, 'cfoTotal');
cfoErr  = m.cfoErrHz;
if isfinite(cfoErr)
    if abs(cfoErr) <= cfoLimitHz
        cfoStatus = 'PASS';
        styles{2} = st.stylePass;
    else
        cfoStatus = 'FAIL (>3.1 kHz)';
        styles{2} = st.styleFail;
    end
    rows(2, :) = {'CFO (Hz)', sprintf('%.1f', cfoTrue), ...
        sprintf('%.1f', cfoEst), sprintf('%+.1f', cfoErr), cfoStatus};
else
    rows(2, :) = {'CFO (Hz)', sprintf('%.1f', cfoTrue), 'N/A', 'N/A', 'N/A (not reached)'};
    styles{2} = st.styleNA;
end

% 3. Timing (ltf1Start)
tTrue = truth.ltf1Start;
tEst = NaN;
if isfield(res, 'ltf') && isstruct(res.ltf) && ...
        isfield(res.ltf, 'ltf1Start') && ~isempty(res.ltf.ltf1Start)
    tEst = res.ltf.ltf1Start;
end
tErr = m.timingErr;
if isfinite(tErr) && isfinite(tEst)
    if abs(tErr) <= 1
        tStatus = 'PASS';
        styles{3} = st.stylePass;
    else
        tStatus = 'FAIL (>1 samp)';
        styles{3} = st.styleFail;
    end
    rows(3, :) = {'Timing (ltf1Start)', sprintf('%d', tTrue), ...
        sprintf('%d', tEst), sprintf('%+d samples', tErr), tStatus};
else
    rows(3, :) = {'Timing (ltf1Start)', sprintf('%d', tTrue), 'N/A', 'N/A', 'N/A (not reached)'};
    styles{3} = st.styleNA;
end

% 4. SIGNAL field
sigTrue = sprintf('%d Mbit/s, %d B', sim.mbps, info.lengthOctets);
if isfield(res, 'signal') && isstruct(res.signal) && isfield(res.signal, 'ok') && ~isempty(res.signal.ok)
    sigEst = sprintf('%s Mbit/s, %s B', fmt_opt(res.signal, 'mbps'), fmt_opt(res.signal, 'lengthOctets'));
    sigMatch = logical(res.signal.ok) && ...
        isequal(res.signal.mbps, sim.mbps) && ...
        isequal(res.signal.lengthOctets, info.lengthOctets);
    if sigMatch
        sigErr = 'Match';
        sigStatus = 'PASS';
        styles{4} = st.stylePass;
    else
        sigErr = 'Mismatch / parity fail';
        sigStatus = 'FAIL';
        styles{4} = st.styleFail;
    end
    rows(4, :) = {'SIGNAL field', sigTrue, sigEst, sigErr, sigStatus};
else
    rows(4, :) = {'SIGNAL field', sigTrue, 'N/A', 'N/A', 'N/A (not reached)'};
    styles{4} = st.styleNA;
end

% 5. BER
if logical(m.lost) || ~isfinite(m.ber)
    rows(5, :) = {'BER', '0', 'Packet lost', sprintf('%d bits', m.nBits), 'FAIL (lost)'};
    styles{5} = st.styleFail;
else
    errStr = sprintf('%d / %d bits', m.bitErrors, m.nBits);
    if m.bitErrors == 0
        berStatus = 'PASS';
        styles{5} = st.stylePass;
    else
        berStatus = 'FAIL (bit errs)';
        styles{5} = st.styleFail;
    end
    rows(5, :) = {'BER', '0', sprintf('%.3e', m.ber), errStr, berStatus};
end

% 6. EVM (dB) — standard Table 90 limit applies to transmitters; reference only.
evmLimit = gui_params('evm_limit', sim.mbps);
if isfinite(m.evmDb) && isfinite(evmLimit)
    evmErr = m.evmDb - evmLimit;
    rows(6, :) = {'EVM (dB)', sprintf('Ref: <= %.1f dB', evmLimit), ...
        sprintf('%.2f dB', m.evmDb), sprintf('%+.2f dB vs ref', evmErr), 'REF (TX std)'};
    styles{6} = st.styleNA;
else
    rows(6, :) = {'EVM (dB)', sprintf('Ref: <= %.1f dB', evmLimit), 'N/A', 'N/A', 'N/A (not reached)'};
    styles{6} = st.styleNA;
end

h.table.Data = rows;
for r = 1:6
    addStyle(h.table, styles{r}, 'cell', [r, 5]);
end

if logical(res.ok) && ~logical(m.lost) && m.bitErrors == 0
    h.banner.Text = sprintf('OK — Status: %s | Packet decoded cleanly (%d bits, EVM %.2f dB).', ...
        char(res.status), m.nBits, m.evmDb);
    h.banner.FontColor = st.passFg;
elseif logical(res.ok)
    h.banner.Text = sprintf('WARNING — Status: %s | %d bit error(s) in %d bits (BER %.3e).', ...
        char(res.status), m.bitErrors, m.nBits, m.ber);
    h.banner.FontColor = st.warnFg;
else
    h.banner.Text = sprintf('FAILED — Status: %s | Packet was not successfully received.', ...
        char(res.status));
    h.banner.FontColor = st.failFg;
end
end

function v = safe_num(s, field)
if isstruct(s) && isfield(s, field) && ~isempty(s.(field)) && isscalar(s.(field))
    v = double(s.(field));
else
    v = NaN;
end
end

function out = fmt_opt(s, field)
if isfield(s, field) && ~isempty(s.(field))
    out = sprintf('%d', s.(field));
else
    out = '?';
end
end
