function yes = exp_mine(ctx, i)
%EXP_MINE True if unit of work number i belongs to this process (ctx.part).
yes = isempty(ctx.part) || mod(i-1,ctx.part(2)) == ctx.part(1)-1;
end
