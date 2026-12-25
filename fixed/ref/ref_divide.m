function q = ref_divide(num,den,rhoBits)
%REF_DIVIDE Restoring divider: floor(num*2^rhoBits/den), clipped to 1.0.
%   q = ref_divide(num,den,rhoBits)
%   num, den: non-negative integers. One quotient bit per step, as in hardware.
%   q = 0 when den = 0.

q = 0;
if den == 0
    return;
end
W = 80;
remainder = bitsll(fi(num,0,W,0),rhoBits);
divisor = fi(den,0,W,0);
quotient = fi(0,0,rhoBits+1,0);
for k = rhoBits:-1:0
    trial = bitsll(divisor,k);
    if remainder >= trial
        remainder(:) = remainder-trial;
        quotient = bitset(quotient,k+1);
    end
end
q = min(double(storedInteger(quotient)),2^rhoBits);
end
