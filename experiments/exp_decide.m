function [T, S] = exp_decide(decision, alt, crit, cheapKey, rejected, reason)
%EXP_DECIDE Weighted totals, hard requirements, tie rule and sensitivity.
%   [T,S] = exp_decide(decision,alt,crit,cheapKey,rejected,reason)
%   crit: array of exp_crit. cheapKey: one row per alternative, smaller is
%   cheaper (further columns break ties). rejected/reason: hard requirements.
%   Totals less than 0.25 below the best are a tie: the cheapest is taken,
%   then the higher total. S: winner when each weight is raised and lowered by
%   half and the others are rescaled to sum 1.

alt = string(alt(:));
n = numel(alt);
if nargin < 5 || isempty(rejected), rejected = false(n,1); end
if nargin < 6 || isempty(reason), reason = strings(n,1); end
rejected = logical(rejected(:));
reason = string(reason(:));
w = [crit.weight];
assert(abs(sum(w)-1) < 1e-9,'exp:weights','Weights must sum to 1.');
assert(~all(rejected),'exp:allRejected', ...
    '%s: every alternative is rejected by a hard requirement, none can be selected.',string(decision));
score = [crit.score];
total = score*w.';

[sel, tied] = pick(total,cheapKey,rejected);
selAll = pick(total,cheapKey,false(n,1));

T = table(repmat(string(decision),n,1),alt,'VariableNames',{'decision','alternative'});
for j = 1:numel(crit)
    T.([crit(j).name '_value']) = crit(j).value;
    T.([crit(j).name '_score']) = crit(j).score;
end
T.total = total;
T.rejected = rejected;
T.reason = reason;
T.tied = tied;
T.selected = (1:n).' == sel;
T.winnerWithoutRejection = (1:n).' == selAll;

S = table();
for j = 1:numel(crit)
    for factor = [0.5 1.5]
        w2 = w;
        w2(j) = w(j)*factor;
        others = [1:j-1, j+1:numel(w)];
        w2(others) = w(others)*(1-w2(j))/sum(w(others));
        t2 = score*w2.';
        k = pick(t2,cheapKey,rejected);
        k2 = pick(t2,cheapKey,false(n,1));
        S = [S; table(string(decision),string(crit(j).name),factor,alt(k),t2(k), ...
            k ~= sel,alt(k2),k2 ~= selAll,'VariableNames',{'decision','criterion', ...
            'weightFactor','winner','total','changes','winnerWithoutRejection', ...
            'changesWithoutRejection'})]; %#ok<AGROW>
    end
end
end

function [k, tied] = pick(total, cheapKey, rejected)
total(rejected) = -Inf;
tied = total > max(total)-0.25+1e-9;
idx = find(tied);
[~,order] = sortrows([cheapKey(idx,:), -total(idx)]);
k = idx(order(1));
tied = tied & nnz(tied) > 1;
end
