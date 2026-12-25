function exp_csv(file, T, settings)
%EXP_CSV Table as CSV below one comment line: name, git commit, seed, MATLAB.
%   Read it with readtable(file,'CommentStyle','#').
[~,name] = fileparts(file);
seed = 'none';
if nargin > 2 && isfield(settings,'seed'), seed = sprintf('%d',settings.seed); end
writetable(T,file);
body = fileread(file);
fid = fopen(file,'w');
closer = onCleanup(@() fclose(fid));
fprintf(fid,'# %s, git %s, seed %s, MATLAB %s\n',name,exp_git(),seed,version('-release'));
fwrite(fid,body);
end
