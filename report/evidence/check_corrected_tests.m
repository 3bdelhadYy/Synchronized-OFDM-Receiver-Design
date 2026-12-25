function check_corrected_tests()
%CHECK_CORRECTED_TESTS Measurements behind the three corrected tests (report).
%   Run from this folder. Prints to the command window; the saved output is
%   check_corrected_tests.txt. Needs the project code (setup.m).
here = fileparts(mfilename('fullpath'));
addpath(fileparts(fileparts(here)));
setup();
p = ofdm_params();
cfg = rx_config();
% The settings in force when the tests were corrected (the first defaults).
cfg.stfThreshold = 0.3;
cfg.stfMinRun = 32;
cfg.ltfMethod = 'firstpath';
cfg.cpMode = 'multi';

% 1. Coarse CFO error against the number of samples before the packet (no noise).
for f = [300e3 -300e3 640e3 -700e3]
    for nb = [0 8 16 24 30 40 100]
        o = simulate_link(struct('snrDb',Inf,'cfoHz',f,'nBefore',nb,'seed',5),cfg);
        e = mod(o.res.cfoCoarse-f+625e3,1.25e6)-625e3;
        fprintf('coarse: CFO %+7.0f Hz, nBefore %3d: error (mod 1.25 MHz) %.2f Hz, lost %d\n', ...
            f,nb,e,o.m.lost);
    end
end

% 2. A packet cut inside the STF.
x = tx_packet(octets_to_bits((0:99)'),12,[1 0 1 1 1 0 1]);
for n = [80 100 110 111 112 120 160]
    r = receiver(x(1:n),cfg,p);
    fprintf('cut STF: %3d samples: status %s, %d values of M above 0.3\n', ...
        n,r.status,sum(r.det.M >= 0.3));
end

% 3. Viterbi traceback 35 and 96 against maximum likelihood (full traceback).
%    K input bits, 300 words, half of them punctured to rate 2/3.
t = poly2trellis(7,[133 171]);
st = RandStream('mt19937ar','Seed',3);
for K = [102 214 1000]
    N = 300;
    tb = [35 96];
    differ = [0 0];
    err = [0 0 0];
    for i = 1:N
        b = [double(rand(st,K-6,1) > .5); zeros(6,1)];
        c = 1-2*convenc(b,t);
        l = c+0.9*randn(st,size(c));
        if i <= N/2
            l(3:4:end) = 0;
            l = l*1.6;
        end
        ml = vitdec(l,t,K,'term','unquant');
        err(3) = err(3)+any(ml ~= b);
        for j = 1:2
            q = vitdec(l,t,min(tb(j),K),'term','unquant');
            differ(j) = differ(j)+any(q ~= ml);
            err(j) = err(j)+any(q ~= b);
        end
    end
    fprintf(['traceback: K %4d, %d words: packet errors tb35 %d, tb96 %d, ML %d; ', ...
        'differ from ML tb35 %d, tb96 %d\n'],K,N,err(1),err(2),err(3),differ(1),differ(2));
end
end
