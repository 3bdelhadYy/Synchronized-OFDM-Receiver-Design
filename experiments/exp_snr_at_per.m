function [snrAt, T, secPerTrial] = exp_snr_at_per(ctx, key, settings, evalFn, nPk, start, step, target, span)
%EXP_SNR_AT_PER SNR at which the packet error rate crosses target (0.1).
%   [snrAt,T] = exp_snr_at_per(ctx,key,settings,evalFn,nPk,start,step)
%   evalFn(snr,n) returns a row of packet error flags, one per alternative, for
%   packet n at snr. The SNR grid grows from start until every alternative is
%   above the target at the low end and below it at the high end. Interpolation
%   is linear in log10(PER) against dB.

if nargin < 8 || isempty(target), target = 0.1; end
if nargin < 9, span = 45-start; end     % highest SNR tried: start+span
tStart = tic;
snr = start;
per = point(start);
while any(per(end,:) > target) && snr(end) < start+span
    snr(end+1) = snr(end)+step; %#ok<AGROW>
    per(end+1,:) = point(snr(end)); %#ok<AGROW>
end
while any(per(1,:) <= target) && snr(1) > -10
    snr = [snr(1)-step, snr]; %#ok<AGROW>
    per = [point(snr(1)); per]; %#ok<AGROW>
end
secPerTrial = toc(tStart)/(numel(snr)*nPk);
logPer = log10(max(per,0.5/nPk));
snrAt = NaN(1,size(per,2));
for a = 1:size(per,2)
    i = find(per(:,a) <= target,1);
    if ~isempty(i) && i > 1
        snrAt(a) = snr(i-1)+step*(logPer(i-1,a)-log10(target))/(logPer(i-1,a)-logPer(i,a));
    end
end
T = array2table([snr(:), repmat(nPk,numel(snr),1), per]);
T.Properties.VariableNames = [{'snrDb','packets'}, compose('per%d',1:size(per,2))];

    function r = point(s)
        rows = exp_trials(ctx,sprintf('%s_snr%+06.1f',key,s),settings,nPk, ...
            @(n) evalFn(s,n),100);
        r = mean(rows,1);
    end
end
