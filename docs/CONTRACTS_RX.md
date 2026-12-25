# Contracts: receiver modules

The shared rules of `CONTRACTS_TX.md` apply. `p = ofdm_params()`, `r_` below is a rate struct from `rate_params`.
Modules never raise an error because of what the signal contains (noise, no packet, too short); they return a flag.

## Group S: synchronization (rx/, plus config/rx_config.m)
- `cfg = rx_config()`; fields and defaults: `stfL`=64, `stfThreshold`=0.3, `stfMinRun`=32,
  `ltfMethod`='firstpath', `ltfThreshold`=0.2, `ltfPathRatio`=0.3, `cpSearch`=4, `backoff`=1, `equalizer`='mmse',
  `pilotTracking`=true.
- `[P, M, E1, E2] = stf_metric(x, L, N)`: L is the window length, N the repetition lag (16 for the STF). P(d) = sum over
  n=0..L-1 of x[d+n+N] conj(x[d+n]) (later sample times conjugate of earlier, so a positive CFO gives a positive angle);
  E1(d) = sum |x[d+n]|^2, E2(d) = sum |x[d+n+N]|^2, M = |P|^2/(E1 E2), for d = 1 ... numel(x)-L-N+1.
  O(numel(x)) moving sums. M is 0 where E1 or E2 is below 1e-10 of its maximum or is zero. Empty if x is too short.
- `det = detect_packet(x, cfg, p)`: first run of at least `stfMinRun` consecutive d with M >= `stfThreshold`.
  Fields: `found`, `plateauStart`, `plateauEnd` (last d of that run), `cfoIdx` (vector of d in the middle half of the
  run), `P`, `M`. Not found: indices are [].
- `dfHz = estimate_coarse_cfo(P, idx, p)`: fs/(2 pi 16) times the angle of sum(P(idx)); idx scalar or vector. NaN if idx is empty.
- `y = correct_cfo(x, dfHz, fs)`: x[n] exp(-j 2 pi df n / fs), n = 0 at the first sample of x.
- `t = ltf_timing(x, searchRange, cfg, p)`: `searchRange` = [first last] candidate starts, clipped to valid values.
  c(d) = sum over n=0..63 of x[d+n] conj(ref[n]); normalized rho(d) = |c(d)|^2 / (Eref * Ex(d)), 0 to 1, zero-energy safe.
  In a pair sum, rho(d+64) is evaluated even when d+64 is outside searchRange; it counts as 0 only if samples run out.
  Methods: 'single' = argmax rho(d); 'pair' = argmax rho(d)+rho(d+64); 'firstpath' = take the 'pair' result d0, then
  the earliest d in [d0-15, d0] whose pair sum is at least `ltfPathRatio` times that of d0. Fields: `found`
  (rho mean of the chosen pair >= `ltfThreshold`), `ltf1Start`, `ltf2Start`, `secondPeakOffset` (argmax of rho near
  ltf1Start+64, minus ltf1Start), `d` and `rho` over the range.
- `[dfHz, Pltf] = estimate_fine_cfo(x, ltf1Start, p)`: the brief's 64-lag formula. NaN if out of bounds.
- `s = cp_timing(x, nominalStart, nSym, cfg, p)`: `nominalStart` is the expected first CP sample of the first symbol. For
  offsets -cpSearch..cpSearch compute |sum of P_CP over symbols| / sqrt(product of the two energy sums). Fields: `offset`
  (argmax), `offsets`, `metric` (vector, 0 to 1, one value per offset), `symStart` = nominalStart+offset, `nUsed` (complete symbols used), `valid`.
- `b = valid_fft_backoff(channelLen, p)`: vector of ISI-free back-offs into the CP, 0 ... Ncp-(channelLen-1);
  empty if the channel is longer than the CP allows. Back-off b means the FFT window starts b samples before the end of the CP.

## Group D: demodulation and decoding (rx/)
- `[Y, ok] = ofdm_demod(x, firstSymStart, nSym, backoff, p)`: `firstSymStart` is the first CP sample. Window of symbol m
  (0-based) starts at firstSymStart+80m+16-backoff. Y is 64 x nSym, MATLAB `fft` scaling.
- `[H, noiseVar, ok] = estimate_channel(x, ltf1Start, backoff, p)`: FFT windows at ltf1Start-backoff and 64 later, averaged,
  divided by the known LTF on active bins; unused bins are 0. noiseVar is a scalar, the per-subcarrier noise variance of one FFT
  output, from the difference of the two symbols. The same back-off as the data absorbs the phase slope.
- `[X, g, v] = equalize_symbols(Y, H, noiseVar, method, p)`: model X = g*S + e, unit symbol energy, e has variance v.
  'zf': X=Y/H, g=1, v=noiseVar/|H|^2. 'mmse': W=conj(H)/(|H|^2+noiseVar), g=|H|^2/(|H|^2+noiseVar), v=g(1-g).
  X is 64xN; g and v are 64x1. Bins with H=0 give X=0, g=1, v=Inf; no NaN or Inf in X. noiseVar=0 must work.
- `[X2, phi] = track_pilot_phase(X, g, v, firstPilotIdx, enabled, p)`: per symbol, phi = angle of the sum over pilots of
  (g/v weight) * X * conj(known pilot); X2 = X exp(-j phi). phi is 1xN. enabled=false returns X and zeros. Handles v=0.
- `llr = demap_symbols(syms, g, v, r_)`: syms 48xN, g and v 48x1 (data bins). Max-log LLR, POSITIVE MEANS BIT 0. Normalizes by g
  (syms/g, v/g^2). One column vector, numel(syms)*Nbpsc x 1, in transmitted (interleaved) bit order. Finite output for v=0 and v=Inf (v=Inf gives 0).
- `out = deinterleave_bits(in, r_)`: inverse of interleave_bits, works on real values.
- `out = depuncture_bits(in, r_)`: inserts 0 at removed positions; output is the serial A0 B0 A1 B1 stream.
- `bits = viterbi_decode(llr, terminated)`: `vitdec`, 'unquant', trellis (7,[133 171]); terminated selects 'term', otherwise 'trunc'.
  Returns numel(llr)/2 bits, including tail. Traceback long enough for punctured codes, shorter for short inputs.
- `s = decode_signal(X48, g48, v48, p)`: terminated decoding, which forces the zero tail and so cannot check it; fields `ok` (even parity, valid RATE,
  LENGTH >= 1), `mbps`, `lengthOctets`,
  `Nsym`, `bits`.
- `[bits, seed, ok] = descramble_data(scrambled)`: recovers the state from the first 7 bits (known zeros), returns
  descrambled bits, the initial seed (1x7, same order as scramble_bits), ok=false if that state is all zero.
- `d = decode_data(X48, g48, v48, mbps, lengthOctets)`: demap, deinterleave, depuncture, decode only the first
  16+8*LENGTH+6 bits as a terminated trellis (scrambled pad bits follow the tail), descramble. Fields `ok` (enough symbols and a nonzero seed;
  it does not mean the bits are free of errors), `psduBits`, `seed`, `llr`. The tail is zeroed after scrambling, so it must not be tested after descrambling.
