function s = exp_style(i)
%EXP_STYLE Line and marker of series i, distinct in black and white.
all = {'-o','--s','-.^',':d','-x','--+','-.*',':p'};
s = all{mod(i-1,numel(all))+1};
end
