function [angleWord,ok] = fx_cordic_angle(v,fx)
%FX_CORDIC_ANGLE Angle of a complex integer by vectoring CORDIC.
%   [angleWord,ok] = fx_cordic_angle(v,fx)
%   v: complex integer of any size below 2^52. angleWord: integer in units of
%   2^-angleBits turn, in [-half, half). ok = false for v = 0 (no angle).

angleWord = 0;
X = real(v);
Y = imag(v);
ok = X ~= 0 || Y ~= 0;
if ~ok
    return;
end
% Normalize so that the larger part has cordicBits-3 bits: full accuracy for
% weak signals, and 2 free bits for the CORDIC gain (1.65) times sqrt(2).
[~,len] = log2(max(abs(X),abs(Y)));
shift = len-(fx.cordicBits-3);
X = floor(X/2^shift);
Y = floor(Y/2^shift);

turn = 2^fx.angleBits;
z = 0;
% CORDIC converges only for the right half plane: rotate by half a turn first.
if X < 0
    X = -X;
    Y = -Y;
    z = turn/2;
end
atanWord = fx_nearest(atan(2.^-(0:fx.cordicIter-1))/(2*pi)*turn);
for i = 0:fx.cordicIter-1
    dx = floor(X/2^i);
    dy = floor(Y/2^i);
    % Each step rotates towards the real axis and records the angle used.
    if Y >= 0
        X = X+dy;
        Y = Y-dx;
        z = z+atanWord(i+1);
    else
        X = X-dy;
        Y = Y+dx;
        z = z-atanWord(i+1);
    end
    assert(abs(X) < 2^(fx.cordicBits-1) && abs(Y) < 2^(fx.cordicBits-1), ...
        'fixed:cordicOverflow','CORDIC word overflow.');
end
angleWord = mod(z+turn/2,turn)-turn/2;
end
