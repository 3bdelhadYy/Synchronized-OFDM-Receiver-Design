function setup()
%SETUP Add project folders to the MATLAB path from any current folder.
% Inputs: none. Output: none.

root = fileparts(mfilename('fullpath'));
folders = {'config','tx','channel','rx','fixed','agc','gui','tests','tests/unit',...
    'tests/system','tests/data','experiments'};

for i = 1:numel(folders)
    folder = fullfile(root, folders{i});
    if exist(folder, 'dir')
        addpath(folder);
    end
end
end
