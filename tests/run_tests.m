function results = run_tests(group, mode, pattern)
%RUN_TESTS Run unit or system tests for the 802.11a project.
%   results = run_tests(group, mode, pattern)
%   group   'unit' (default), 'system', or 'all'
%   mode    'quick' (default) or 'full', exported as OFDM_TEST_MODE
%   pattern optional case-insensitive substring used to select test files

if nargin < 1 || isempty(group)
    group = 'unit';
end
if nargin < 2 || isempty(mode)
    mode = 'quick';
end
if nargin < 3 || isempty(pattern)
    pattern = '';
end
if ~ischar(group) && ~isstring(group)
    error('ofdm:badGroup', 'group must be ''unit'', ''system'', or ''all''.');
end
if ~ischar(mode) && ~isstring(mode)
    error('ofdm:badMode', 'mode must be ''quick'' or ''full''.');
end
group = lower(char(group));
mode = lower(char(mode));
pattern = char(pattern);
if ~any(strcmp(group, {'unit', 'system', 'all'}))
    error('ofdm:badGroup', 'group must be ''unit'', ''system'', or ''all''.');
end
if ~any(strcmp(mode, {'quick', 'full'}))
    error('ofdm:badMode', 'mode must be ''quick'' or ''full''.');
end

root = fileparts(fileparts(mfilename('fullpath')));
oldDir = pwd;
oldMode = getenv('OFDM_TEST_MODE');
restore = onCleanup(@() restore_environment(oldDir, oldMode));

cd(root);
setup();
setenv('OFDM_TEST_MODE', mode);

if strcmp(group, 'unit')
    folders = {'tests/unit'};
elseif strcmp(group, 'system')
    folders = {'tests/system'};
else
    folders = {'tests/unit', 'tests/system'};
end

files = {};
for f = 1:numel(folders)
    folder = fullfile(root, folders{f});
    if ~exist(folder, 'dir')
        continue;
    end
    listing = dir(fullfile(folder, 'test_*.m'));
    for k = 1:numel(listing)
        if isempty(pattern) || contains(lower(listing(k).name), lower(pattern))
            files{end + 1} = fullfile(folder, listing(k).name); %#ok<AGROW>
        end
    end
end

if isempty(files)
    fprintf('No test files matched group ''%s'' and pattern ''%s''.\n', group, pattern);
    error('ofdm:noTests', 'No test files found.');
end

results = matlab.unittest.TestResult.empty();
for k = 1:numel(files)
    r = runtests(files{k});
    results = [results, r]; %#ok<AGROW>
end

nTotal = numel(results);
nPassed = sum([results.Passed]);
nFailed = nTotal - nPassed;
fprintf('\nTest summary (%s, %s): %d passed, %d failed, %d total.\n', ...
    group, mode, nPassed, nFailed, nTotal);
if nFailed > 0
    error('ofdm:testFailure', '%d test(s) failed.', nFailed);
end
end

function restore_environment(oldDir, oldMode)
if isempty(oldMode)
    setenv('OFDM_TEST_MODE', '');
else
    setenv('OFDM_TEST_MODE', oldMode);
end
cd(oldDir);
end
