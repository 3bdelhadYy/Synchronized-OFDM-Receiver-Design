function gui_screenshots()
%GUI_SCREENSHOTS Save the GUI pictures used in the report to report/figures.
%   One run on the medium channel, 20 dB, CFO 100 kHz, other settings default.
here = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(here)));
setup();
out = fullfile(here,'..','figures');
f = ofdm_gui('Visible','off');
api = f.UserData;
api.controls.channel.Value = 'medium';
api.controls.cfo.Value = 100;
api.run();

api.mainTabGroup.SelectedTab = api.tabs.stages;
stages = api.views.stages;
stages.tabGroup.SelectedTab = stages.tabs(2);        % STF metric
save_view(f,fullfile(out,'gui_stages.png'));

api.mainTabGroup.SelectedTab = api.tabs.results;
save_view(f,fullfile(out,'gui_results.png'));

api.mainTabGroup.SelectedTab = api.tabs.fixed;
api.views.fixed.run();
save_view(f,fullfile(out,'gui_fixed.png'));
close(f);
end

function save_view(f, file)
drawnow;
pause(2);
exportapp(f,file);
fprintf('saved %s\n',file);
end
