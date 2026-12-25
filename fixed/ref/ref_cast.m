function [q,nSat] = ref_cast(value,wordBits,fracBits,mode)
%REF_CAST Round a value into sW.F, saturate, and count the clipped elements.
%   [q,nSat] = ref_cast(value,wordBits,fracBits,mode)
%   value: real fi or double. mode: fi rounding method ('Nearest' or 'Floor').
%   q carries no local fimath: sums and products stay at full precision.

wide = fi(value,1,wordBits+32,fracBits,'RoundingMethod',mode);
limits = range(fi(0,1,wordBits,fracBits));
nSat = nnz(wide > limits(2) | wide < limits(1));
q = removefimath(fi(wide,1,wordBits,fracBits,'OverflowAction','Saturate'));
end
