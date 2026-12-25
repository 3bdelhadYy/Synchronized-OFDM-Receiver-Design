function u = exp_upper95(errors, trials)
%EXP_UPPER95 One-sided 95% Clopper-Pearson upper bound, as in ber_sweep.
%   With no errors it is 1-0.05^(1/n), about 3/n. It assumes independent trials.
u = ones(size(errors));
trials = trials.*ones(size(errors));
none = errors == 0 & trials > 0;
u(none) = 1-0.05.^(1./trials(none));
some = errors > 0 & errors < trials;
u(some) = betaincinv(0.95,errors(some)+1,trials(some)-errors(some));
end
