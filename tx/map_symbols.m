function syms = map_symbols(bits, r)
%MAP_SYMBOLS Map 802.11a coded bits to normalized constellation symbols.
% Inputs: bits (0/1 column), r (rate struct). Output: syms (complex column).
bits = bits(:);
Nbpsc = r.Nbpsc;
if mod(numel(bits),Nbpsc) ~= 0
    error('ofdm:badMapBits','bit count must be a multiple of Nbpsc.');
end
groups = reshape(bits,Nbpsc,[]);
if Nbpsc == 1
    I = -1+2*groups(1,:);
    Q = zeros(1,size(groups,2));
elseif Nbpsc == 2
    I = -1+2*groups(1,:);
    Q = -1+2*groups(2,:);
elseif Nbpsc == 4
    I = qam16(groups(1:2,:));
    Q = qam16(groups(3:4,:));
else
    I = qam64(groups(1:3,:));
    Q = qam64(groups(4:6,:));
end
syms = r.Kmod*(I(:)+1i*Q(:));
end

function out = qam16(bits)
code = [bits(1,:);bits(2,:)];
index = code(1,:)*2 + code(2,:);
levels = [-3,-1,3,1];
out = levels(index+1);
end

function out = qam64(bits)
code = [bits(1,:);bits(2,:);bits(3,:)];
index = code(1,:)*4 + code(2,:)*2 + code(3,:);
levels = [-7,-5,-1,-3,7,5,1,3];
out = levels(index+1);
end
