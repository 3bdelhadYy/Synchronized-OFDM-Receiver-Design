function exp_save_decision(ctx, name, T, S, settings)
%EXP_SAVE_DECISION results/decisions/<name>.csv and <name>_sensitivity.csv.
exp_write(ctx.decisions,name,T,settings);
exp_csv(fullfile(ctx.decisions,[name '_sensitivity.csv']),S,settings);
disp(T);
fprintf('Sensitivity of %s: %d of %d weight changes alter the selection.\n', ...
    name,nnz(S.changes),height(S));
end
