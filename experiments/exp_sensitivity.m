function exp_sensitivity(mode)
%EXP_SENSITIVITY Join the sensitivity checks of all decisions made so far.
if nargin < 1, mode = 'full'; end
ctx = exp_ctx('sensitivity',mode);
S = table();
for k = 1:8
    file = fullfile(ctx.decisions,sprintf('d%d_sensitivity.csv',k));
    if isfile(file)
        S = [S; readtable(file,'TextType','string','Delimiter',',','CommentStyle','#', ...
            'ReadVariableNames',true)]; %#ok<AGROW>
    end
end
if ~isempty(S)
    exp_csv(fullfile(ctx.decisions,'sensitivity.csv'),S);
end
end
