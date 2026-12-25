function y = exp_noise(len, seed, n)
%EXP_NOISE Noise-only record number n (unit power complex Gaussian).
s = RandStream('mrg32k3a','Seed',seed);
s.Substream = n;
y = (randn(s,len,1)+1i*randn(s,len,1))/sqrt(2);
end
