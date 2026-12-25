function h = gui_text_message(parent, st, getInputsFcn, setBusyFcn, setStatusFcn)
%GUI_TEXT_MESSAGE Build the Text Message transmit/receive tab.
%   h = gui_text_message(parent, st, getInputsFcn, setBusyFcn, setStatusFcn)
%   converts a typed sentence into PSDU octets, calls simulate_link, and
%   displays the received sentence with wrong characters marked or "packet lost".

g = uigridlayout(parent, [5, 1], 'RowHeight', {'fit', 'fit', 'fit', 'fit', '1x'}, ...
    'Padding', [10 10 10 10], 'RowSpacing', 8);

hasDeps = gui_params('has_func', 'simulate_link') && ...
          gui_params('has_func', 'octets_to_bits') && ...
          gui_params('has_func', 'bits_to_octets');

h = struct();
h.available = hasDeps;

if ~hasDeps
    lbl = uilabel(g, 'Text', ...
        ['Text message mode is not available yet ' ...
         '(missing simulate_link, octets_to_bits, or bits_to_octets).'], ...
        'FontSize', 13, 'FontColor', st.muted, 'WordWrap', 'on', ...
        'HorizontalAlignment', 'center');
    lbl.Layout.Row = 3;
    h.notice = lbl;
    h.button = [];
    h.input  = [];
    h.output = [];
    h.send   = @() setStatusFcn('Text message mode is not available yet.', 'warn');
    return;
end

uilabel(g, 'Text', 'Type a sentence to transmit as PSDU octets (uses current left-panel settings):', ...
    'FontWeight', 'bold', 'FontColor', st.dark);

sendGrid = uigridlayout(g, [1, 2], 'ColumnWidth', {'1x', 'fit'}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 8);
efMsg = uieditfield(sendGrid, 'text', ...
    'Value', 'Hello 802.11a OFDM receiver!', ...
    'Tooltip', 'ASCII sentence (1 to 4095 bytes) sent as PSDU octets.');
btnSend = uibutton(sendGrid, 'Text', 'Send Message', ...
    'BackgroundColor', st.blue, 'FontColor', [1 1 1], 'FontWeight', 'bold', ...
    'Tooltip', 'Encode sentence to octets/bits and run simulate_link.');

lblStatus = uilabel(g, 'Text', 'Ready to send a message.', ...
    'FontSize', 12, 'FontWeight', 'bold', 'FontColor', st.muted, 'WordWrap', 'on');

lblHelp = uilabel(g, 'Text', ...
    'Legend: "^" under a character marks a mismatch; non-printable bytes are shown as ".".', ...
    'FontColor', st.muted, 'FontSize', 10);

txtDiff = uitextarea(g, 'Editable', 'off', 'FontName', st.monoFont, ...
    'FontSize', 11, 'Value', {'Sent and received comparison will appear here.'});

h.input  = efMsg;
h.button = btnSend;
h.notice = lblStatus;
h.help   = lblHelp;
h.output = txtDiff;
h.send   = @() send_message(h, st, getInputsFcn, setBusyFcn, setStatusFcn);

btnSend.ButtonPushedFcn = @(~, ~) h.send();
end

function send_message(h, st, getInputsFcn, setBusyFcn, setStatusFcn)
if ~gui_params('has_func', 'simulate_link') || ...
        ~gui_params('has_func', 'octets_to_bits') || ...
        ~gui_params('has_func', 'bits_to_octets')
    h.notice.Text = 'Text message mode is not available yet.';
    h.notice.FontColor = st.failFg;
    return;
end

[ok, sim, cfg, ~] = getInputsFcn();
if ~ok
    h.notice.Text = 'Fix invalid settings in the left panel first.';
    h.notice.FontColor = st.failFg;
    return;
end

rawText = char(h.input.Value);
if isempty(rawText)
    h.notice.Text = 'Please enter at least 1 character to send.';
    h.notice.FontColor = st.failFg;
    return;
end

bytes = double(uint8(rawText));
if numel(bytes) > 4095
    h.notice.Text = sprintf('Message too long (%d bytes; max 4095 octets).', numel(bytes));
    h.notice.FontColor = st.failFg;
    return;
end

setBusyFcn(true);
cleanup = onCleanup(@() setBusyFcn(false));
setStatusFcn(sprintf('Transmitting %d-byte text message...', numel(bytes)), 'info');
drawnow;

try
    sim.psduBits = octets_to_bits(bytes(:));
    sim.lengthOctets = numel(bytes);
    out = simulate_link(sim, cfg);

    sentDisp = bytes_to_printable(bytes);
    if logical(out.m.lost) || ~logical(out.res.ok) || ...
            isempty(out.res.psduBits) || numel(out.res.psduBits) ~= numel(sim.psduBits)
        reason = 'unknown';
        if isfield(out.res, 'status') && ~isempty(out.res.status)
            reason = char(string(out.res.status));
        end
        h.notice.Text = sprintf('Packet lost (%s).', reason);
        h.notice.FontColor = st.failFg;
        h.output.Value = {
            ['Sent (' num2str(numel(bytes)) ' bytes): ' sentDisp], ...
            ['Received: packet lost (' reason ')']
        };
        setStatusFcn(sprintf('Text message: packet lost (%s).', reason), 'fail');
        return;
    end

    rxBytes = double(bits_to_octets(out.res.psduBits(:))).';
    rxDisp = bytes_to_printable(rxBytes);

    nBytes = min(numel(bytes), numel(rxBytes));
    wrongMask = bytes(1:nBytes) ~= rxBytes(1:nBytes);
    nWrong = sum(wrongMask);
    marker = repmat(' ', 1, nBytes);
    marker(wrongMask) = '^';

    if nWrong == 0
        h.notice.Text = sprintf('Received cleanly: %d / %d characters match (BER = 0).', ...
            nBytes, nBytes);
        h.notice.FontColor = st.passFg;
        setStatusFcn('Text message received with 0 character errors.', 'pass');
    else
        h.notice.Text = sprintf('Received with errors: %d / %d character(s) wrong (BER = %.3e).', ...
            nWrong, nBytes, out.m.ber);
        h.notice.FontColor = st.warnFg;
        setStatusFcn(sprintf('Text message: %d / %d character(s) wrong.', nWrong, nBytes), 'warn');
    end

    % Wrap lines in 60-character blocks so alignment stays readable at 1366x768.
    lines = {};
    width = 60;
    for s = 1:width:nBytes
        e = min(nBytes, s + width - 1);
        lines{end + 1} = sprintf('Sent: %s', sentDisp(s:e)); %#ok<AGROW>
        lines{end + 1} = sprintf('Recv: %s', rxDisp(s:e)); %#ok<AGROW>
        lines{end + 1} = sprintf('Diff: %s', marker(s:e)); %#ok<AGROW>
        lines{end + 1} = ''; %#ok<AGROW>
    end
    h.output.Value = lines;
catch ME
    msg = sprintf('Text message failed: %s', ME.message);
    h.notice.Text = msg;
    h.notice.FontColor = st.failFg;
    setStatusFcn(msg, 'fail');
end
end

function s = bytes_to_printable(b)
s = char(b(:).');
bad = (b < 32) | (b > 126);
s(bad) = '.';
end
