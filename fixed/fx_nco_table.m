function [cosTable,sinTable] = fx_nco_table(fx)
%FX_NCO_TABLE Cosine and sine table of one turn, integers sA.(A-2).
%   [cosTable,sinTable] = fx_nco_table(fx)
%   A ROM in hardware: 2^ncoTableBits entries of ncoAmpBits.

phase = 2*pi*(0:2^fx.ncoTableBits-1).'/2^fx.ncoTableBits;
scale = 2^(fx.ncoAmpBits-2);
cosTable = fx_nearest(cos(phase)*scale);
sinTable = fx_nearest(sin(phase)*scale);
end
