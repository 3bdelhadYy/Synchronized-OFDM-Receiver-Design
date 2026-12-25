function exp_estimate(ctx, seconds)
%EXP_ESTIMATE Print the expected full-run time (tiny mode) or the time taken.
if ctx.tiny
    fprintf('TIME %s: expected full run %.1f min (one process), tiny run %.0f s\n', ...
        ctx.name,seconds/60,toc(ctx.started));
else
    fprintf('TIME %s: done in %.1f min\n',ctx.name,toc(ctx.started)/60);
end
end
