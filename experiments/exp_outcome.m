function o = exp_outcome(res, info, p)
%EXP_OUTCOME Compare a receiver result with what was sent (as simulate_link).
%   o.lost, o.packetError (lost or any bit error), o.bitErrors (NaN if lost),
%   o.evm (linear mean error power, NaN if lost).
o = struct('lost',true,'packetError',true,'bitErrors',NaN,'evm',NaN);
if ~strcmp(res.status,'ok') || res.mbps ~= info.rate || res.lengthOctets ~= info.lengthOctets
    return;
end
o.lost = false;
o.bitErrors = sum(res.psduBits ~= info.psduBits);
o.packetError = o.bitErrors > 0;
err = res.Xeq(p.dataBins,:)./res.g(p.dataBins)-info.dataSyms;
o.evm = mean(abs(err(:)).^2);
end
