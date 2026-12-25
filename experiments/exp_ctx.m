function ctx = exp_ctx(name, mode, part)
%EXP_CTX Folders and mode of one experiment.
%   ctx = exp_ctx(name,mode,part), mode 'full' (default) or 'tiny'. Tiny runs
%   write under results/tiny only, so that trial numbers never reach the report.
%   part = [k n] computes only every n-th unit of work (the k-th), for running
%   in n MATLAB processes; [] does all of it and writes the outputs.

if nargin < 2 || isempty(mode), mode = 'full'; end
if nargin < 3, part = []; end
assert(any(strcmp(mode,{'tiny','full'})),'exp:mode','mode must be tiny or full.');
root = fileparts(fileparts(mfilename('fullpath')));
addpath(root);
setup();

ctx = struct('name',name,'mode',mode,'tiny',strcmp(mode,'tiny'),'part',part, ...
    'unit',0,'started',tic);
if ctx.tiny
    ctx.out = fullfile(root,'results','tiny');
    ctx.fig = fullfile(ctx.out,'figures');
else
    ctx.out = fullfile(root,'results');
    ctx.fig = fullfile(root,'report','figures');
end
ctx.partial = fullfile(ctx.out,'partial',name);
ctx.decisions = fullfile(ctx.out,'decisions');
% The decision runs and checks were made with the settings of their time. They
% are records: a rerun with later defaults must not replace them.
first = fullfile(ctx.decisions,[name '.csv']);
assert(ctx.tiny || isempty(regexp(name,'^[ds]\d$','once')) || ~isfile(first), ...
    'exp:protected','%s exists and is protected. Move it away to run %s again.',first,name);
if ctx.tiny
    % Recompute every time and load the code first, so the timing means something.
    if isempty(part) && exist(ctx.partial,'dir'), rmdir(ctx.partial,'s'); end
    warm_up();
    ctx.started = tic;
end
for d = {ctx.out,ctx.fig,ctx.partial,ctx.decisions}
    if ~exist(d{1},'dir'), mkdir(d{1}); end
end
end

function warm_up()
y = exp_packet(struct('snrDb',20),1,1);
receiver(y,rx_config(),ofdm_params());
receiver_fixed(y,rx_config(),ofdm_params(),fixed_config());
end
