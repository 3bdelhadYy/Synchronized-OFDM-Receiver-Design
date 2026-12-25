function v = ref_int(f)
%REF_INT Stored integer of a fi value as double (the fast code's number).
%   v = ref_int(f), f real or complex fi with at most 53 significant bits.

if isreal(f)
    v = double(storedInteger(f));
else
    v = complex(double(storedInteger(real(f))),double(storedInteger(imag(f))));
end
end
