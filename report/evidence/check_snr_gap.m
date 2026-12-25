function check_snr_gap(root,part)
% per-subcarrier Es/N0 sweep, 12 Mbit/s, 1000 octets, flat; adds receiver losses one at a time
cd(root); setup; p=ofdm_params(); cfg=rx_config(); s=RandStream('mt19937ar','Seed',20+part);
N=150; b=p.dataBins; g=ones(48,1);
for es=[3 4 5 6 7 8]
  nv=10^(-es/10); e=zeros(1,5); L=1000;
  for k=1:N
    bits=double(rand(s,8*L,1)>.5); [x,info]=tx_packet(bits,12,[1 0 1 1 1 0 1]);
    if part==1
      n=sqrt(nv/2)*complex(randn(s,size(info.dataSyms)),randn(s,size(info.dataSyms)));
      d=decode_data(info.dataSyms+n,g,nv*g,12,L); e(1)=e(1)+~isequal(d.psduBits,bits);           % ideal
      h=1+sqrt(nv/4)*complex(randn(s,48,1),randn(s,48,1));                                       % 2-symbol estimate
      d=decode_data((info.dataSyms+n)./h,g,nv./abs(h).^2,12,L); e(2)=e(2)+~isequal(d.psduBits,bits);
    else
      snr=es-10*log10(64/52);  % same Es/N0 per active subcarrier in the time domain
      [y,t]=run_channel(x,struct('h',1,'nBefore',300,'nAfter',100,'cfoHz',0,'snrDb',snr,'fs',p.fs,'stream',s));
      r=receiver(y,cfg,p); e(3)=e(3)+~(r.ok && isequal(r.psduBits,bits));                         % full receiver
      q=r; q.yFine=y; q.ltf.ltf1Start=t.ltf1Start; q.signalStart=[]; q.cp=[];
      c=cfg; c.cpMode='off'; q1=demod_decode(q,c,p); e(4)=e(4)+~(q1.ok && isequal(q1.psduBits,bits)); % perfect sync, tracking on
      c.pilotTracking=false; q1=demod_decode(q,c,p); e(5)=e(5)+~(q1.ok && isequal(q1.psduBits,bits)); % perfect sync, tracking off
    end
  end
  fprintf('part %d Es/N0 %d dB (n=%d) PER: %s\n',part,es,N,mat2str(e/N,3));
end
end
