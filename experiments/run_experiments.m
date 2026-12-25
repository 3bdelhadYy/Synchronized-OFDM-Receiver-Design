function run_experiments(names, mode, part)
%RUN_EXPERIMENTS Run experiments, alone or as one of several MATLAB processes.
%   run_experiments()                      ber, sync, figs, fixed, agc; one process
%   run_experiments({'ber','d1'},'tiny')   a quick trial of some of them
%   run_experiments(names,'full',[k 3])    part k of 3: computes and saves every
%     third unit of work. Start k = 1, 2 and 3 in three MATLAB processes (no
%     more), and when all have ended run run_experiments(names) once: it loads
%     the saved work and writes the tables and figures.
%   A stopped run goes on where it was. Saved work does not notice changes of
%   the receiver code: delete results/partial after changing it.

known = {'ber','sync','figs','fixed','agc','d1','d2','d3','d4','d5','d6','d7','d8', ...
    's1','s2','s3','s4'};
% The default is the final runs; the decision experiments are done once.
if nargin < 1 || isempty(names), names = {'ber','sync','figs','fixed','agc'}; end
if nargin < 2 || isempty(mode), mode = 'full'; end
if nargin < 3, part = []; end
names = cellstr(names);
assert(all(ismember(names,known)),'exp:name','Names are: %s.',strjoin(known,', '));
addpath(fileparts(mfilename('fullpath')));

failed = {};
for i = 1:numel(names)
    fprintf('\n=== %s ===\n',names{i});
    try
        feval(['exp_' names{i}],mode,part);
    catch err
        fprintf(2,'%s failed: %s\n',names{i},getReport(err));
        failed{end+1} = names{i}; %#ok<AGROW>
    end
end
if isempty(part) && any(startsWith(names,'d')), exp_sensitivity(mode); end
assert(isempty(failed),'exp:failed','Failed: %s.',strjoin(failed,', '));
end
