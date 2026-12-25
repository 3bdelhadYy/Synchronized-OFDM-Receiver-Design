function saved = gui_export(fig, ctx, outDir)
%GUI_EXPORT Export figures (PDF/PNG), tables (CSV), and settings to results/gui/.
%   saved = gui_export(fig, ctx) exports with a millisecond timestamp so files
%   are never overwritten silently. Optional outDir overrides results/gui/.

if nargin < 3 || isempty(outDir)
    guiDir = fileparts(mfilename('fullpath'));
    repoRoot = fileparts(guiDir);
    outDir = fullfile(repoRoot, 'results', 'gui');
end
if ~exist(outDir, 'dir')
    mkdir(outDir);
end

stamp = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss_SSS'));
saved = {};

% 1. Settings used (CSV key/value table).
settingsPath = unique_path(outDir, sprintf('ofdm_settings_%s.csv', stamp));
settingsTbl = build_settings_table(ctx);
writetable(settingsTbl, settingsPath);
saved{end + 1} = settingsPath;

% 2. Active GUI view as PDF and PNG via exportapp.
activeTag = sanitize_name(ctx.activeTabName);
pdfPath = unique_path(outDir, sprintf('ofdm_%s_%s.pdf', activeTag, stamp));
pngPath = unique_path(outDir, sprintf('ofdm_%s_%s.png', activeTag, stamp));
exportapp(fig, pdfPath);
exportapp(fig, pngPath);
saved{end + 1} = pdfPath;
saved{end + 1} = pngPath;

% 3. Tables (CSV) when populated.
if ~isempty(ctx.resultsData)
    pRes = unique_path(outDir, sprintf('ofdm_results_%s.csv', stamp));
    tRes = cell2table(ctx.resultsData, 'VariableNames', ...
        {'Metric', 'True', 'Estimate', 'Error', 'Status'});
    writetable(tRes, pRes);
    saved{end + 1} = pRes;
end

if ~isempty(ctx.sweepData)
    pSw = unique_path(outDir, sprintf('ofdm_ber_sweep_%s.csv', stamp));
    tSw = cell2table(ctx.sweepData, 'VariableNames', ...
        {'Rate_Mbps', 'SNR_dB', 'Bits', 'Errors', 'BER', ...
         'BER_Upper95', 'Packets', 'Lost_Packets', 'PER', 'PER_Upper95'});
    writetable(tSw, pSw);
    saved{end + 1} = pSw;
end

if ~isempty(ctx.fixedData)
    pFx = unique_path(outDir, sprintf('ofdm_float_vs_fixed_%s.csv', stamp));
    tFx = cell2table(ctx.fixedData, 'VariableNames', ...
        {'Metric', 'Float', 'Fixed', 'Difference'});
    writetable(tFx, pFx);
    saved{end + 1} = pFx;
end
end

function t = build_settings_table(ctx)
raw = ctx.rawInputs;
cpModeVal = 'multi';
if isfield(raw, 'cpMode') && ~isempty(raw.cpMode)
    cpModeVal = char(raw.cpMode);
end
names = {
    'timestamp'; 'mbps'; 'lengthOctets'; 'channel'; 'snrDb'; 'noNoise'; ...
    'cfoKhz'; 'nBefore'; 'nAfter'; 'seed'; 'equalizer'; 'pilotTracking'; ...
    'cpMode'; 'stfThreshold'; 'stfL'; 'activeTab'
};
vals = {
    char(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss.SSS')); ...
    num2str(raw.mbps); ...
    num2str(raw.lengthOctets); ...
    char(raw.channel); ...
    num2str(raw.snrDb); ...
    char(string(logical(raw.noNoise))); ...
    num2str(raw.cfoKhz); ...
    num2str(raw.nBefore); ...
    num2str(raw.nAfter); ...
    num2str(raw.seed); ...
    char(raw.equalizer); ...
    char(string(logical(raw.pilotTracking))); ...
    cpModeVal; ...
    num2str(raw.stfThreshold); ...
    num2str(raw.stfL); ...
    char(ctx.activeTabName)
};
t = table(names, vals, 'VariableNames', {'Parameter', 'Value'});
end

function pathOut = unique_path(folder, fileName)
pathOut = fullfile(folder, fileName);
if exist(pathOut, 'file') == 0
    return;
end
[d, n, e] = fileparts(pathOut);
k = 1;
while exist(pathOut, 'file') ~= 0
    pathOut = fullfile(d, sprintf('%s_%d%s', n, k, e));
    k = k + 1;
end
end

function s = sanitize_name(in)
s = lower(char(string(in)));
s = regexprep(s, '[^a-z0-9]+', '_');
s = regexprep(s, '^_+|_+$', '');
if isempty(s)
    s = 'view';
end
end
