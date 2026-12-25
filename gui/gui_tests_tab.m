function h = gui_tests_tab(parent, st, setBusyFcn, setStatusFcn)
%GUI_TESTS_TAB Build the Tests tab wired to tests/run_tests.m.
%   h = gui_tests_tab(parent, st, setBusyFcn, setStatusFcn) provides Unit and
%   System test runners (quick/full) and handles missing system tests cleanly.
%   h.run(group, mode, pattern) runs the tests; pattern (optional) selects files.

g = uigridlayout(parent, [4, 1], 'RowHeight', {'fit', 'fit', 'fit', '1x'}, ...
    'Padding', [10 10 10 10], 'RowSpacing', 8);

lblTitle = uilabel(g, 'Text', 'Automated Test Runner (tests/run_tests.m)', ...
    'FontSize', 13, 'FontWeight', 'bold', 'FontColor', st.dark);

hasRunTests = gui_params('has_func', 'run_tests');
sysDir = find_system_test_dir();
hasSysTests = ~isempty(sysDir) && ~isempty(dir(fullfile(sysDir, 'test_*.m')));

btnGrid = uigridlayout(g, [1, 4], 'ColumnWidth', {'1x', '1x', '1x', '1x'}, ...
    'Padding', [0 0 0 0], 'ColumnSpacing', 8);

btnUnitQuick = uibutton(btnGrid, 'Text', 'Unit Tests (Quick)', ...
    'Tooltip', 'Run unit tests in quick mode.');
btnUnitFull  = uibutton(btnGrid, 'Text', 'Unit Tests (Full)', ...
    'Tooltip', 'Run unit tests in full mode.');
btnSysQuick  = uibutton(btnGrid, 'Text', 'System Tests (Quick)', ...
    'Tooltip', 'Run system tests in quick mode.');
btnSysFull   = uibutton(btnGrid, 'Text', 'System Tests (Full)', ...
    'Tooltip', 'Run system tests in full mode.');

lblNotice = uilabel(g, 'Text', '', 'WordWrap', 'on', 'FontColor', st.muted);
outArea = uitextarea(g, 'Editable', 'off', 'FontName', st.monoFont, ...
    'FontSize', 10, 'Value', {'Select a test button above to run tests.'});

if ~hasRunTests
    lblNotice.Text = 'run_tests.m is not available yet on the MATLAB path.';
    lblNotice.FontColor = st.failFg;
    btnUnitQuick.Enable = 'off';
    btnUnitFull.Enable  = 'off';
    btnSysQuick.Enable  = 'off';
    btnSysFull.Enable   = 'off';
elseif ~hasSysTests
    lblNotice.Text = 'No system tests exist yet in tests/system/. Unit tests are ready.';
    lblNotice.FontColor = st.warnFg;
else
    lblNotice.Text = 'Unit and system tests are available.';
    lblNotice.FontColor = st.passFg;
end

h = struct();
h.title = lblTitle;
h.notice = lblNotice;
h.output = outArea;
h.buttons = [btnUnitQuick, btnUnitFull, btnSysQuick, btnSysFull];
h.hasRunTests = hasRunTests;
h.hasSysTests = hasSysTests;
h.run = @(grp, mode, varargin) execute_tests(h, grp, mode, st, ...
    setBusyFcn, setStatusFcn, varargin{:});

btnUnitQuick.ButtonPushedFcn = @(~, ~) h.run('unit', 'quick');
btnUnitFull.ButtonPushedFcn  = @(~, ~) h.run('unit', 'full');
btnSysQuick.ButtonPushedFcn  = @(~, ~) h.run('system', 'quick');
btnSysFull.ButtonPushedFcn   = @(~, ~) h.run('system', 'full');
end

function sysDir = find_system_test_dir()
guiDir = fileparts(mfilename('fullpath'));
repoRoot = fileparts(guiDir);
cand = fullfile(repoRoot, 'tests', 'system');
if exist(cand, 'dir')
    sysDir = cand;
else
    sysDir = '';
end
end

function execute_tests(h, group, mode, st, setBusyFcn, setStatusFcn, pattern)
if nargin < 7
    pattern = '';
end
if ~gui_params('has_func', 'run_tests')
    h.notice.Text = 'run_tests.m is not available yet.';
    h.notice.FontColor = st.failFg;
    return;
end

if strcmpi(group, 'system')
    sysDir = find_system_test_dir();
    if isempty(sysDir) || isempty(dir(fullfile(sysDir, 'test_*.m')))
        msg = 'No system tests exist yet in tests/system/. Nothing was run.';
        h.notice.Text = msg;
        h.notice.FontColor = st.warnFg;
        h.output.Value = {msg};
        setStatusFcn(msg, 'warn');
        return;
    end
end

setBusyFcn(true);
cleanup = onCleanup(@() setBusyFcn(false));
setStatusFcn(sprintf('Running %s tests (%s)...', group, mode), 'info');
h.output.Value = {sprintf('Running %s tests in %s mode...', group, mode)};
drawnow;

try
    % Run inside a helper using diary so stdout is preserved even when
    % run_tests raises ofdm:testFailure.
    [rawText, res, caughtErr] = run_tests_captured(group, mode, pattern);
    % Drop the command-window hyperlink and bold tags that diary can keep.
    rawText = regexprep(rawText, '</?(a|strong)(\s[^>]*)?>', '');
    rawLines = cellstr(splitlines(string(rawText)));
    if isempty(caughtErr)
        nTotal = numel(res);
        nPassed = sum([res.Passed]);
        nFailed = nTotal - nPassed;
        summary = sprintf('Summary (%s, %s): %d passed, %d failed, %d total.', ...
            group, mode, nPassed, nFailed, nTotal);
        h.notice.Text = summary;
        if nFailed == 0
            h.notice.FontColor = st.passFg;
            setStatusFcn(summary, 'pass');
        else
            h.notice.FontColor = st.failFg;
            setStatusFcn(summary, 'fail');
        end
        h.output.Value = [format_test_results(res, summary).'; rawLines(:)];
    elseif strcmp(caughtErr.identifier, 'ofdm:noTests')
        msg = sprintf('No %s test files exist yet.', group);
        h.notice.Text = msg;
        h.notice.FontColor = st.warnFg;
        h.output.Value = [{msg}; rawLines(:)];
        setStatusFcn(msg, 'warn');
    elseif strcmp(caughtErr.identifier, 'ofdm:testFailure')
        % run_tests raises instead of returning results, so read its printout.
        [summary, failedNames] = parse_failed_run(rawText, group, mode);
        if isempty(summary)
            summary = sprintf('Test run reported: %s', caughtErr.message);
        end
        h.notice.Text = summary;
        h.notice.FontColor = st.failFg;
        failLines = strcat({'[FAIL] '}, failedNames(:));
        h.output.Value = [{summary; ''}; failLines; {''}; rawLines(:)];
        setStatusFcn(summary, 'fail');
    else
        msg = sprintf('Test run stopped with an error: %s', caughtErr.message);
        h.notice.Text = msg;
        h.notice.FontColor = st.failFg;
        h.output.Value = [{msg; ''}; rawLines(:)];
        setStatusFcn(msg, 'fail');
    end
catch ME
    msg = sprintf('Test runner failed: %s', ME.message);
    h.notice.Text = msg;
    h.notice.FontColor = st.failFg;
    h.output.Value = {msg, sprintf('Identifier: %s', ME.identifier)};
    setStatusFcn(msg, 'fail');
end
end

function [rawText, res, caughtErr] = run_tests_captured(group, mode, pattern)
% Capture command-window output even when run_tests throws on failed tests.
diaryFile = [tempname '.log'];
diary(diaryFile);
cleanup = onCleanup(@() close_diary(diaryFile));
res = [];
caughtErr = [];
try
    res = run_tests(group, mode, pattern);
catch ME
    caughtErr = ME;
end
diary off;
if exist(diaryFile, 'file') ~= 0
    rawText = fileread(diaryFile);
else
    rawText = '';
end
clear cleanup;
end

function close_diary(diaryFile)
diary off;
if exist(diaryFile, 'file') ~= 0
    delete(diaryFile);
end
end

function [summary, failedNames] = parse_failed_run(rawText, group, mode)
% Counts from the run_tests summary line, names from the "Failure Summary" tables.
summary = '';
counts = regexp(rawText, ...
    'Test summary \([^)]*\): (\d+) passed, (\d+) failed, (\d+) total', ...
    'tokens', 'once');
if ~isempty(counts)
    summary = sprintf('Summary (%s, %s): %s passed, %s failed, %s total.', ...
        group, mode, counts{:});
end
rows = regexp(rawText, '^ +(\S+/[^\r\n]+?) +X(?=\s)', 'tokens', 'lineanchors');
failedNames = unique(cellfun(@(t) t{1}, rows, 'UniformOutput', false), 'stable');
end

function lines = format_test_results(res, summary)
lines = {summary, ''};
for k = 1:numel(res)
    if res(k).Passed
        tag = 'PASS';
    elseif res(k).Incomplete
        tag = 'SKIP';
    else
        tag = 'FAIL';
    end
    lines{end + 1} = sprintf('[%s] %s (%.3f s)', tag, res(k).Name, res(k).Duration); %#ok<AGROW>
end
end
