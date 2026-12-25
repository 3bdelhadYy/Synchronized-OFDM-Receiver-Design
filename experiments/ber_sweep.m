function b = ber_sweep(sim, snrList, cfg, opts, progressFcn)
%BER_SWEEP Bit and packet error rates against SNR.
%   b = ber_sweep(sim,snrList,cfg,opts,progressFcn)
%   sim and cfg are as for simulate_link; sim.snrDb and sim.seed are replaced.
%   opts: minErrors (100), maxPackets (200), seed (1). An SNR point stops at
%   minErrors bit errors or maxPackets packets.
%   progressFcn(b,k,nPackets), optional, is called after every packet; it
%   returns true to cancel.
%   b: column vectors snrDb, nPackets, nLost, nPacketErrors, nBits, nErrors,
%   ber, berUpper95, per, perUpper95, and the flag cancelled.
%   ber counts received packets only (NaN if there are none); per also counts
%   lost packets.

defaults = struct('minErrors',100,'maxPackets',200,'seed',1);
if nargin < 4 || isempty(opts)
    opts = defaults;
end
for name = fieldnames(defaults).'
    if ~isfield(opts,name{1})
        opts.(name{1}) = defaults.(name{1});
    end
end
if nargin < 5
    progressFcn = [];
end

snrList = snrList(:);
zero = zeros(numel(snrList),1);
c = struct('snrDb',snrList,'nPackets',zero,'nLost',zero, ...
    'nPacketErrors',zero,'nBits',zero,'nErrors',zero);
cancelled = false;

for k = 1:numel(snrList)
    sim.snrDb = snrList(k);
    while ~cancelled && c.nPackets(k) < opts.maxPackets && c.nErrors(k) < opts.minErrors
        n = c.nPackets(k)+1;
        sim.seed = [opts.seed k n];     % packet (k,n) can be repeated on its own
        out = simulate_link(sim,cfg);

        c.nPackets(k) = n;
        if out.m.lost
            c.nLost(k) = c.nLost(k)+1;
        else
            c.nBits(k) = c.nBits(k)+out.m.nBits;
            c.nErrors(k) = c.nErrors(k)+out.m.bitErrors;
            c.nPacketErrors(k) = c.nPacketErrors(k)+out.m.packetError;
        end
        if ~isempty(progressFcn)
            cancelled = logical(progressFcn(add_rates(c,false),k,n));
        end
    end
end
b = add_rates(c,cancelled);
end

function b = add_rates(c,cancelled)
% Turn the counts into error rates with one-sided 95% upper bounds.
b = c;
b.ber = c.nErrors./c.nBits;          % NaN if no packet was received
b.berUpper95 = upper95(c.nErrors,c.nBits);
b.berUpper95(c.nBits == 0) = NaN;
b.per = (c.nLost+c.nPacketErrors)./c.nPackets;
b.perUpper95 = upper95(c.nLost+c.nPacketErrors,c.nPackets);
b.cancelled = cancelled;
end

function u = upper95(errors,trials)
% Clopper-Pearson bound: the largest error probability that would still give
% this few errors 5% of the time. With no errors it is 1-0.05^(1/n), about 3/n.
% It assumes independent errors. Decoder bit errors come in bursts, so read the
% packet bound as the reliable one.
u = ones(size(errors));             % no trials, or every trial failed
none = errors == 0 & trials > 0;
u(none) = 1-0.05.^(1./trials(none));
some = errors > 0 & errors < trials;
u(some) = betaincinv(0.95,errors(some)+1,trials(some)-errors(some));
end
