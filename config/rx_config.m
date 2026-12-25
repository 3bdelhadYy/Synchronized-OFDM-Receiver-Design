function cfg = rx_config()
%RX_CONFIG Return the default 802.11a receiver synchronization settings.
% Inputs: none. Output: cfg (receiver configuration structure).

cfg = struct();
cfg.stfL = 64;
cfg.stfThreshold = 0.2;
cfg.stfMinRun = 16;
cfg.ltfMethod = 'pair';
cfg.ltfThreshold = 0.2;
cfg.ltfPathRatio = 0.3;
cfg.cpSearch = 4;
cfg.backoff = 1;
cfg.equalizer = 'mmse';
cfg.pilotTracking = true;
cfg.cpMode = 'first';
end
