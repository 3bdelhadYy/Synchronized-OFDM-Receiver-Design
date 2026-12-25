# Contracts: complete receiver and simulation

The rules of `CONTRACTS_TX.md` and `CONTRACTS_RX.md` apply.

- `res = receiver(x, cfg, p)` (rx/). Chain: detect, coarse CFO, LTF timing, fine CFO, CP timing, FFT, channel estimate, equalize, track, decode.
  Never raises an error because of the signal. All fields always exist; stages not reached hold []. Fields:
  `ok`, `status` ('ok','no_packet','no_ltf','bad_signal','truncated','bad_data'), `det` (detect_packet), `cfoCoarse`, `cfoFine`, `cfoTotal` (Hz),
  `yCoarse`, `yFine` (samples after each correction), `ltf` (ltf_timing), `H` (64x1), `noiseVar`, `signal` (decode_signal), `cp` (cp_timing),
  `signalStart`, `dataStart`, `Yraw` (64xN, data symbols before equalization), `Xeq` (64xN, after equalizer and tracking), `g`, `v`, `phi` (1xN),
  `mbps`, `lengthOctets`, `data` (decode_data), `psduBits`.
- `out = simulate_link(sim, cfg)` (experiments/): one packet through transmitter, channel and receiver. `sim` fields and defaults: `mbps`=12,
  `lengthOctets`=100, `psduBits`=[] (random if empty, otherwise used), `channel`='flat', `snrDb`=20, `cfoHz`=0, `nBefore`=100, `nAfter`=100, `seed`=1.
  The same seed gives the same result. `out` fields: `sim`, `x`, `info` (tx_packet), `y`, `truth` (run_channel), `res` (receiver), and `m`:
  `detected`, `lost` (no PSDU of the right length), `cfoErrHz`, `timingErr` (samples, ltf1Start), `nBits`, `bitErrors` (NaN if lost), `ber`, `packetError`, `evmDb`.
- `b = ber_sweep(sim, snrList, cfg, opts, progressFcn)` (experiments/): `opts` fields `minErrors`=100, `maxPackets`=200, `seed`=1.
  `progressFcn(b, k, nPackets)` is optional, is called after every packet, and returns true to cancel. `b` has column vectors `snrDb`, `nPackets`, `nLost`, `nPacketErrors`,
  `nBits`, `nErrors` (received packets only), `ber`, `berUpper95`, `per` (lost packets count as errors), `perUpper95`. With zero errors the upper bound is
  1-0.05^(1/n). Also `cancelled`.
- Later: `fx = fixed_config()` with numeric fields `inputBits`, `ncoPhaseBits`, `ncoAmpBits`, `cordicIter`, and `res = receiver_fixed(x, cfg, p, fx)` with the same
  result fields plus `overflowCount` (fixed/). `[y, gainDb] = agc(x, agcCfg)`, `agcCfg = agc_config()` (agc/).

## Details that decide correctness

- LTF search range comes from the detected plateau and must contain the true LTF1 for every channel profile, with margin.
- `cfg.cpMode` (add to rx_config): 'off' (LTF timing only), 'first' (metric of one symbol), 'multi' (SIGNAL and up to 7 data symbols; default). CP timing starts from the
  LTF result. If it moves the data window by o samples relative to the LTF window, Y(k) is multiplied by exp(-j 2 pi k o/64), k = signed subcarrier, so that H still fits.
  `res.cp` holds the result; `signalStart` and `dataStart` include o.
  o is limited to at most `cfg.backoff` (and `res.cp.offset`, `symStart` hold the limited value; `metric` is unchanged): a later window takes samples of the next symbol.
- SIGNAL uses pilot index 0 and data symbols 1, 2, ...; both use the same H, back-off and tracking.
- 'truncated': SIGNAL is valid but its length needs more samples than received. 'bad_data': decode_data returns ok=false. `ok` means the chain finished; it does not
  mean the bits are correct (only the simulation knows that).
- simulate_link draws payload, scrambler seed (nonzero) and noise from streams derived from `sim.seed`; it never touches the global random stream.
- `m.lost` is true if status is not 'ok' or the decoded length or rate differs from the sent one. `m.evmDb` = 10 log10(mean |Xeq./g - sent|^2) over data bins and symbols
  (sent symbols have mean power 1), NaN if lost. Errors in Hz and samples are estimate - truth, NaN if the stage was not reached.
- ber_sweep: packet n at SNR point k uses a seed that depends only on (opts.seed, k, n), so results can be split and repeated. An SNR point stops at `minErrors` bit errors
  or `maxPackets`.

## Shared back end and fixed-point

- `res = demod_decode(res, cfg, p)` (rx/) does everything after synchronization: needs `res.yFine` and `res.ltf`, fills all later fields, `ok` and `status`. `receiver` and
  `receiver_fixed` both call it, so that they differ only in synchronization and CFO compensation.
- `fixed/` replaces: received samples, STF correlation and energies, coarse and fine CFO phase (CORDIC), NCO and complex multiplication, LTF and CP correlation. FFT and later
  steps stay in floating point.
- `fx = fixed_config()` numeric fields: `inputBits`=12, `ncoPhaseBits`, `ncoAmpBits`, `cordicIter`, plus others as needed (each commented with format, rounding, overflow rule).
- `res = receiver_fixed(x, cfg, p, fx)`: fields of `receiver` plus `overflowCount` (scalar total) and `overflow` (struct, one count per signal).
- Fast code uses scaled integers held in doubles (every value must stay below 2^53, checked). `fi` reference versions live in `fixed/ref/` and must agree bit for bit.
- `fx.inputGain` is the gain from the units of x to converter full scale (+-1 for I and Q separately). The default puts the simulator's nominal level at -12 dBFS. On the output of
  `agc` it must be 1. 0 dBFS means mean(|x|^2) = 1. In `receiver_fixed`, `cfoCoarse` and `cfoTotal` are the quantized frequencies the NCO applies.
