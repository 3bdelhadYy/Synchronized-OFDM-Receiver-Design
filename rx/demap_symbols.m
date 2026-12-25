function llr = demap_symbols(syms, g, v, r_)
%DEMAP_SYMBOLS Compute max-log PAM LLRs; positive means bit 0.
% I and Q are independent, then grouped in transmitted bit order.
g = g(:);
v = v(:);
if size(syms,1) ~= 48 || numel(g) ~= 48 || numel(v) ~= 48
    error('ofdm:badDemap','syms and equalizer values must contain 48 data bins.');
end
z = syms./g;
vn = v./(g.^2);

if r_.Nbpsc == 1
    Li = pam_llr(real(z),vn,[-1 1],[0;1]);
    llr = Li;
elseif r_.Nbpsc == 2
    levels = r_.Kmod*[-1 1];
    Li = pam_llr(real(z),vn,levels,[0;1]);
    Lq = pam_llr(imag(z),vn,levels,[0;1]);
    llr = zeros(96,size(syms,2));
    for s = 1:48
        llr((s-1)*2+1:s*2,:) = [Li(s,:);Lq(s,:)];
    end
elseif r_.Nbpsc == 4
    levels = r_.Kmod*[-3 -1 3 1];
    labels = [0 0;0 1;1 0;1 1];
    Li = pam_llr(real(z),vn,levels,labels);
    Lq = pam_llr(imag(z),vn,levels,labels);
    llr = zeros(192,size(syms,2));
    for s = 1:48
        li = Li((s-1)*2+1:s*2,:);
        lq = Lq((s-1)*2+1:s*2,:);
        llr((s-1)*4+1:s*4,:) = [li;lq];
    end
else
    levels = r_.Kmod*[-7 -5 -1 -3 7 5 1 3];
    labels = [0 0 0;0 0 1;0 1 0;0 1 1;1 0 0;1 0 1;1 1 0;1 1 1];
    Li = pam_llr(real(z),vn,levels,labels);
    Lq = pam_llr(imag(z),vn,levels,labels);
    llr = zeros(288,size(syms,2));
    for s = 1:48
        li = Li((s-1)*3+1:s*3,:);
        lq = Lq((s-1)*3+1:s*3,:);
        llr((s-1)*6+1:s*6,:) = [li;lq];
    end
end
llr(~isfinite(llr)) = 0;
llr = llr(:);
end

function llr = pam_llr(z,vn,levels,labels)
llr = zeros(size(z,1)*size(labels,2),size(z,2));
for s = 1:size(z,1)
    dist = abs(z(s,:).' - levels).^2;
    for b = 1:size(labels,2)
        d0 = min(dist(:,labels(:,b)==0),[],2);
        d1 = min(dist(:,labels(:,b)==1),[],2);
        diff = d1-d0;
        if isinf(vn(s))
            out = zeros(1,size(z,2));
        elseif vn(s)==0
            out = diff.'; % Finite sign-preserving limit at zero variance.
        else
            out = (diff.'/vn(s));
        end
        llr((s-1)*size(labels,2)+b,:) = out;
    end
end
llr(~isfinite(llr)) = 0;
end
