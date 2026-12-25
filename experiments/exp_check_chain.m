function exp_check_chain()
%EXP_CHECK_CHAIN Stop if exp_sync_chain + demod_decode differs from receiver.
cfg = rx_config();
p = ofdm_params();
for n = 1:6
    y = exp_packet(struct('snrDb',3+3*n,'channel','medium'),9000,n);
    a = receiver(y,cfg,p);
    b = exp_sync_chain(y,cfg,p);
    if ~isempty(b.yFine), b = demod_decode(b,cfg,p); end
    same = strcmp(a.status,b.status) && isequaln(a.cfoTotal,b.cfoTotal) && ...
        (~a.ok || isequal(a.psduBits,b.psduBits));
    assert(same,'exp:chain','exp_sync_chain no longer matches receiver.m.');
end
end
