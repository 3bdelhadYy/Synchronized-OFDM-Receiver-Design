function s = exp_git()
%EXP_GIT Short commit of the project and the code folders not yet committed.
persistent text
if isempty(text)
    root = fileparts(fileparts(mfilename('fullpath')));
    [bad,hash] = system(sprintf('git -C "%s" rev-parse --short HEAD',root));
    if bad
        text = 'unknown';
    else
        text = strtrim(hash);
        [~,list] = system(sprintf(['git -C "%s" status --porcelain -- ' ...
            'rx tx channel config fixed agc experiments/simulate_link.m'],root));
        lines = strtrim(splitlines(strtrim(string(list))));
        lines = lines(lines ~= "");
        if ~isempty(lines)
            text = char(text+" (uncommitted: "+join(extractAfter(lines," "),' ')+")");
        end
    end
end
s = text;
end
