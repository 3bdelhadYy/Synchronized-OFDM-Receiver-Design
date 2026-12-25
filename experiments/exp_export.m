function exp_export(f, ctx, file)
%EXP_EXPORT Save a figure as vector PDF in the figure folder and close it.
exportgraphics(f,fullfile(ctx.fig,file),'ContentType','vector','BackgroundColor','white');
close(f);
end
