function [angleWord,ok] = ref_cordic_angle(v,fx)
%REF_CORDIC_ANGLE fi reference of fx_cordic_angle.
%   [angleWord,ok] = ref_cordic_angle(v,fx), v: complex stored integer.

angleWord = 0;
ok = v ~= 0;
if ~ok
    return;
end
wideX = fi(real(v),1,54,0);
wideY = fi(imag(v),1,54,0);
len = 0;
largest = max(abs(real(v)),abs(imag(v)));
while floor(largest/2^len) > 0
    len = len+1;
end
C = fx.cordicBits;
shift = len-(C-3);
if shift >= 0
    wideX = bitsra(wideX,shift);
    wideY = bitsra(wideY,shift);
else
    wideX = bitsll(wideX,-shift);
    wideY = bitsll(wideY,-shift);
end
X = ref_cast(wideX,C,0,'Floor');
Y = ref_cast(wideY,C,0,'Floor');

% The angle register wraps: a full turn is exactly one overflow.
A = fx.angleBits;
z = fi(0,1,A,0,fimath('OverflowAction','Wrap'));
if X < 0
    X(:) = -X;
    Y(:) = -Y;
    z(:) = fi(-2^(A-1),1,A,0);
end
for i = 0:fx.cordicIter-1
    step = ref_cast(atan(2^-i)/(2*pi)*2^A,A,0,'Nearest');
    dx = bitsra(X,i);
    dy = bitsra(Y,i);
    if Y >= 0
        X(:) = X+dy;
        Y(:) = Y-dx;
        z(:) = z+step;
    else
        X(:) = X-dy;
        Y(:) = Y+dx;
        z(:) = z-step;
    end
end
angleWord = ref_int(z);
end
