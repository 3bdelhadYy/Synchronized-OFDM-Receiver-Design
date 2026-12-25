function check_ltf_pair()
%CHECK_LTF_PAIR Values of rho and of the pair sum on a clean preamble (report).
%   Run from this folder; saved output is check_ltf_pair.txt. LTF1 starts at
%   sample 193 (1-based). Data samples after the preamble are random noise-like.
here = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(here)));
setup();
p = ofdm_params();
x = [tx_stf(p); tx_ltf(p)];
s = RandStream('mt19937ar','Seed',1);
data = complex(randn(s,400,1),randn(s,400,1));
x = [x; data*sqrt(mean(abs(x).^2)/mean(abs(data).^2))];
ref = ifft(p.ltfFreq);
rho = @(d) abs(ref'*x(d:d+63))^2/((ref'*ref)*(x(d:d+63)'*x(d:d+63)));
d0 = 193;
for off = [-64 0 64]
    fprintf('offset %+d: rho %.3f, pair sum %.3f\n',off,real(rho(d0+off)), ...
        real(rho(d0+off)+rho(d0+off+64)));
end
side = arrayfun(@(t) real(rho(d0+t)),[-15:-1 1:15]);
fprintf('largest rho within 15 samples of LTF1: %.3f\n',max(side));
end
