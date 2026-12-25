function rows = exp_trials(ctx, key, settings, nTrials, fn, batch)
%EXP_TRIALS Run fn(n), n = 1..nTrials, saving every batch so a run can resume.
%   rows = exp_trials(ctx,key,settings,nTrials,fn,batch)
%   fn(n) returns one numeric row. A saved batch is reused only if it was made
%   with the same settings. A changed receiver is not detected: delete
%   results/partial after changing code.

if nargin < 6, batch = 200; end
rows = [];
for first = 1:batch:nTrials
    idx = first:min(first+batch-1,nTrials);
    file = fullfile(ctx.partial,sprintf('%s_%06d_%06d.mat',key,idx(1),idx(end)));
    if isfile(file)
        s = load(file);
        if isequaln(s.settings,settings)
            rows = [rows; s.rows]; %#ok<AGROW>
            continue;
        end
    end
    part = [];
    for j = 1:numel(idx)
        row = fn(idx(j));
        if j == 1, part = zeros(numel(idx),numel(row)); end
        part(j,:) = row;
    end
    save_atomic(file,part,settings);
    rows = [rows; part]; %#ok<AGROW>
end
end

function save_atomic(file, rows, settings) %#ok<INUSD>
% A run stopped while saving must not leave half a file behind.
tmp = [tempname(fileparts(file)) '.mat'];
save(tmp,'rows','settings');
movefile(tmp,file,'f');
end
