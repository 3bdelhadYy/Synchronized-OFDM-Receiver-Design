function exp_write(folder, name, T, settings)
%EXP_WRITE Table as CSV and MAT, settings and seed beside it.
exp_csv(fullfile(folder,[name '.csv']),T,settings);
save(fullfile(folder,[name '.mat']),'T','settings');
fid = fopen(fullfile(folder,[name '_settings.txt']),'w');
closer = onCleanup(@() fclose(fid));
fprintf(fid,'%s\nMATLAB %s\ngit %s\n%s\n',name,version('-release'),exp_git(), ...
    jsonencode(settings,'PrettyPrint',true));
end
