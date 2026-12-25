function q = fx_nearest(v)
%FX_NEAREST Round to the nearest integer, ties towards +infinity.
%   q = fx_nearest(v), v real or complex (each part is rounded on its own).
%   This is fi's 'Nearest' mode: add half an LSB and truncate in hardware.

if isreal(v)
    q = floor(v)+double(v-floor(v) >= 0.5);
else
    q = complex(fx_nearest(real(v)),fx_nearest(imag(v)));
end
end
