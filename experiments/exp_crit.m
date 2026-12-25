function c = exp_crit(name, weight, value, score)
%EXP_CRIT One criterion: measured values and their scores, one per alternative.
c = struct('name',name,'weight',weight,'value',value(:),'score',score(:));
end
