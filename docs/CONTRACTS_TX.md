# Contracts: configuration, transmitter, channel

Shared rules
- Signals are complex double column vectors at 20 MHz. Bits are double column vectors of 0/1.
- MATLAB indices are 1-based. A "start" index is the first sample of the item.
- Time-domain scaling is MATLAB `ifft` (1/64), as in Annex G. No windowing, no overlap.
- Subcarrier k (-26..26) is FFT bin `mod(k,64)+1`.
- One public function per file, file name = function name. Help text states purpose, inputs, outputs.
- Invalid arguments raise an error with an identifier such as `ofdm:badRate`.

## config/
- `p = ofdm_params()`; struct fields: `fs`=20e6, `Nfft`=64, `Ncp`=16, `Nsym`=80,
  `dataSc` (48x1 ascending), `pilotSc`=[-21;-7;7;21], `pilotVals`=[1;1;1;-1],
  `pilotPolarity` (127x1 of +-1, Eq. 25), `activeSc` (52x1 ascending),
  `dataBins`, `pilotBins`, `activeBins` (FFT bins, same order as the Sc lists),
  `stfFreq`, `ltfFreq` (64x1, FFT bin order), `stfLen`=160, `ltfLen`=160, `ltfGi`=32, `preambleLen`=320.
- `r = rate_params(mbps)` for 6 9 12 18 24 36 48 54; fields: `mbps`, `modulation`
  ('BPSK','QPSK','16QAM','64QAM'), `Nbpsc`, `Ncbps`, `Ndbps`, `codeRate` ('1/2','2/3','3/4'),
  `codeRateNum`, `puncVec` (column, 1=keep, applied to the serial stream A0 B0 A1 B1 ...),
  `Kmod`, `rateBits` (4x1, R1..R4).

## tx/
- `bits = octets_to_bits(octets)`, `octets = bits_to_octets(bits)`: LSB of each octet first.
- `s = tx_stf(p)` 160x1. `s = tx_ltf(p)` 160x1 (32 guard samples, then two 64-sample symbols).
- `out = scramble_bits(bits, seed)`: seed is 1x7, seed(1)=X1 ... seed(7)=X7. Also descrambles.
- `coded = conv_encode(bits)`: rate 1/2, serial A0 B0 A1 B1 ..., zero initial state.
- `out = puncture_bits(coded, r)`.
- `out = interleave_bits(bits, r)`: any whole number of OFDM symbols, each interleaved separately.
- `syms = map_symbols(bits, r)`: normalized constellation points, Tables 82-85.
- `[x, grid] = ofdm_modulate(dataSyms, firstPilotIdx, p)`: `dataSyms` is 48xN; symbol n (0-based)
  uses pilot polarity p_(firstPilotIdx+n), index modulo 127; x is 80N x 1; grid is 64xN in bin order.
- `[x, bits, syms] = tx_signal_field(mbps, lengthOctets, p)`: 80x1, 24x1, 48x1.
- `[x, info] = tx_packet(psduBits, mbps, seed)`: seed optional, default [1 0 1 1 1 0 1].
  psduBits length is a multiple of 8, 1 to 4095 octets. `info` fields: `rate`, `seed`, `lengthOctets`,
  `Nsym`, `psduBits`, `signalBits`, `dataBits` (SERVICE+PSDU+tail+pad, before scrambling),
  `scrambledBits` (tail zeroed), `codedBits` (after puncturing), `interleavedBits`, `dataSyms` (48xNsym),
  `grid` (64xNsym), and start indices `stfStart`=1, `ltfStart`=161, `ltf1Start`=193, `ltf2Start`=257,
  `signalStart`=321, `dataStart`=401.

## channel/
- `y = apply_cfo(x, dfHz, fs)`: y[n] = x[n] exp(+j 2 pi df n / fs), n = 0 at the first sample of x.
- `y = apply_timing_offset(x, nBefore, nAfter)`: adds zero samples before and after.
- `y = apply_multipath(x, h)`: full linear convolution, length(x)+length(h)-1 samples.
- `h = channel_profiles(name)`: fixed, documented, unit-energy complex taps (column). First tap nonzero.
  'flat' (1 tap), 'short' (last tap at delay 4), 'medium' (delay 8), 'long' (delay 15),
  'beyond_cp' (delay 24, with significant energy past delay 16). No spectral null deeper than 20 dB
  below the mean on active subcarriers for the first four.
- `[y, noiseVar] = apply_awgn(x, snrDb, sigPower, stream)`: noiseVar = sigPower/10^(snrDb/10) is the total
  complex noise variance per sample, half in each of I and Q. snrDb = Inf adds nothing. stream is an
  optional RandStream.
- `[y, truth] = run_channel(x, cfg)`: order is multipath, timing offset, CFO, AWGN. Optional cfg fields
  and defaults: `h`=1, `nBefore`=0, `nAfter`=0, `cfoHz`=0, `snrDb`=Inf, `fs`=20e6, `stream`=[].
  sigPower is the mean power of the multipath output over its first length(x) samples, so zero padding
  does not change the SNR. `truth` fields: `packetStart`=nBefore+1, `ltf1Start`=packetStart+192,
  `signalStart`=packetStart+320, `dataStart`=packetStart+400, `cfoHz`, `snrDb`, `noiseVar`, `sigPower`, `h`.
