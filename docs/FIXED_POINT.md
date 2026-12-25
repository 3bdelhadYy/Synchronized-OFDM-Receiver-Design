# Fixed-point synchronization

Code: `fixed/` (fast, scaled integers held in doubles) and `fixed/ref/` (`fi` reference of each arithmetic block).
`res = receiver_fixed(x, cfg, p, fx)` with `fx = fixed_config()`. The FFT and everything after it (`demod_decode`) stay in floating point.

Notation: `sW.F` is signed, W bits, F fraction bits; `uW.F` is unsigned. Widths below are for the defaults
B = `inputBits` = 8, `ncoAmpBits` = 8, `cordicIter` = 8, g = `ncoGuardBits` = 2, so a corrected sample has Wy = B+1+g = 11 bits.
STF window L = 64. The defaults come from the decision matrix (`docs/DECISIONS.md`).

## 1. Input scaling

**Full scale (FS = 1.0) is the largest I or Q value.** I and Q have their own converters, so each is limited to [-1, 1) separately.
A level in dBFS is the complex sample power, 10 log10 mean(I² + Q²). Each of I and Q is 3 dB below it.

`fx.inputGain` is the gain from the units of `x` to FS. It is the only input scaling.

| Source of `x` | `inputGain` | Level at the converter |
|---|---|---|
| Simulator or transmitter (default) | 10^(-12/20) / (sqrt(52)/64) = 2.23 | -12 dBFS |
| Output of `agc()` | **1** (set it yourself) | the AGC target, `agcCfg.targetDb` |

Using the default after the AGC would apply the gain twice and clip.

**Why this level.** OFDM samples are nearly Gaussian, so there is a trade between clipping and quantization noise.

- Quantization: two parts, each with step 2^(1-B), give SQNR = 6.02 B + level + 1.76 dB. At 12 bits and -11 dBFS that is 63.0 dB (measured 63.1).
- Clipping: the probability per I or Q value is erfc(10^(-level/20)): 4.7e-3 at -6 dBFS, 6.7e-5 at -9, 2e-8 at -12.
- Peaks: OFDM packets do go above full scale at -12 dBFS, rarely (see below).

Measured quantization plus clipping of clean 54 Mbit/s packets (input SQNR, dB):

| level (dBFS) | -3 | -6 | -8 | -9 | -10 | -11 | -12 | -15 | -18 | -24 |
|---|---|---|---|---|---|---|---|---|---|---|
| B = 6 | 19.7 | 28.4 | **29.6** | 28.8 | 28.1 | 26.9 | 25.9 | 23.1 | 19.9 | 13.9 |
| B = 8 | 20.1 | 31.2 | 39.4 | **40.4** | 39.9 | 39.0 | 38.0 | 34.8 | 32.0 | 25.9 |
| B = 12 | 20.2 | 31.6 | 43.3 | 51.3 | **63.8** | 63.1 | 61.9 | 59.0 | 56.1 | 50.0 |

At the default 8 bits the best level for these packets is -9 dBFS (40.4 dB). The default stays at -12 dBFS, the AGC target, which costs
2.4 dB of SQNR (38.0 dB). The headroom is kept because at -9 dBFS every peak below is 3 dB higher and the AGC needs room for its gain error,
while 38 dB is already far above the SNR any rate needs (8 bits lose 0.1 dB at 54 Mbit/s).

**Peaks at -12 dBFS** (largest I or Q value, FS = 1.0):

| Part | Peak | Comment |
|---|---|---|
| STF / LTF | 0.32 / 0.36 | fixed |
| SIGNAL | 1.045 | all 8 rates × 4095 lengths: only 6 Mbit/s, LENGTH 3846 exceeds FS (one sample); the other rates stay below 0.91 |
| data, random payload | 0.75 to 0.98; 9 Mbit/s 1.12 | 500 packets of 100 octets per rate, random scrambler seed |
| data, all zeros, all ones, 1010, 1100 | up to 0.93 | all 127 seeds |
| data, payload equal to the scrambler sequence | 1.25 to 1.88 | the scrambled bits become constant and the subcarriers add up in one sample |

Clip rate with random CFO, the same clean and with 20 dB noise: nothing at seven rates; at 9 Mbit/s 0.4 per million I/Q values
(1 packet of 500).

**Is -12 dBFS right?** Yes for scrambled (random-like) data, which is what the scrambler is for. It is not safe against a payload chosen
to cancel the scrambler: in a clean channel such packets decode at 6 to 18 Mbit/s, but give 24, 123, 345 and 381 bit errors (of 800) at
24, 36, 48 and 54 Mbit/s, while the floating-point receiver has none. At -18 dBFS the worst peak is 0.94 FS and all eight decode without
errors (these decoding runs used 12 bits). At the default 8 bits -18 dBFS would cost 6 dB of SQNR, so the default stays at -12,
the AGC target.

## 2. Signals

Growth: a product of two W-bit signed numbers fits 2W bits; a complex product adds two of them (+1 bit); a sum of n terms adds ceil(log2 n) bits.
Rounding names are the `fi` ones: Nearest = add half an LSB and truncate; Floor = truncate.

| Signal | Format | Range | Growth and reason | Rounding / overflow |
|---|---|---|---|---|
| input I, Q | s8.7 | [-1, 1) FS | ADC model | Nearest / **saturate, counted** |
| STF product x(d+n+16)·conj x(d+n) | s17.14 | ±2 | 2B+1 | exact |
| STF P, E1, E2 | s23.14 | ±128 | 17 + log2 64 | exact / cannot overflow |
| normalized P, E1, E2 | s18.0 | ±2^17 | block shift, see 3 | Floor / cannot overflow |
| detection constant | u10.10 | 0.1999 | cfg threshold 0.2 | Nearest |
| sum of P over the plateau | s32.14 | | 23 + `cfoSumLog2` = 9 (at most 512 terms; an STF plateau has under 100) | exact / cannot overflow |
| CORDIC x, y | s20.0 | | input normalized to 17 bits + 2 bits for gain 1.65 · sqrt 2 | Floor / cannot overflow |
| angle | s24.0, LSB = 2^-24 turn | [-½, ½) turn | full turn = one wrap | atan table Nearest / **wraps** (correct for angles) |
| NCO frequency word | LSB = 2^-24 turn per sample | ±2^19 (±625 kHz) | angle / 16 (coarse) or / 64 (fine) is a shift | Nearest |
| phase accumulator | u24.24 turn | [0, 1) turn | | **wraps** (one turn) |
| table address | u12.0 | 4096 entries | top bits of the phase | Floor |
| cos, sin | s8.6 | [-1, 1] | one integer bit so that ±1 is exact | Nearest |
| sample × phasor | s16.13 | ±2 | 8+8 bits, two terms | exact |
| corrected sample | s11.9 | [-2, 2) | +1 bit: a rotation can raise I or Q by sqrt 2; g = 2 more fraction bits | Nearest / saturate, counted (cannot occur) |
| fine CFO sum P_LTF | s29.18 | | 2·11+1 + log2 64 | exact / cannot overflow |
| LTF reference | s8.9 | ±0.16 | largest value uses 82 of 127 | Nearest |
| LTF correlation c | s26.18 | | 11+8+1 + log2 64 | exact / cannot overflow |
| LTF window energy | s29.18 | | 2·11+1 + log2 64 | exact / cannot overflow |
| normalized energy, c | u18.0, s19.0 | | block shift, see 4 | Floor |
| metric rho | u17.16 | [0, 1] | divider output | Floor / clipped to 1 |
| pair sum | u18.16 | [0, 2] | +1 bit | exact |
| first-path ratio | u8.8 | 0.3 | | Nearest |
| CP symbol sum (the default `cpMode` 'first') | s27.18 | | 2·11+1 + log2 16 | exact / cannot overflow |
| CP sum over 8 symbols ('multi') | s30.18 | | 27 + log2 8 | exact / cannot overflow |

`res.overflow` counts saturations per signal (`input`, `stfCorr`, `stfEnergy`, `cfoSum`, `ncoCoarse`, `ltfCorr`, `ltfEnergy`,
`fineCorr`, `fineEnergy`, `ncoFine`, `cpSum`); `res.overflowCount` is the total. By the widths above only `input` can be nonzero.

## 3. Detection without division

The test M ≥ T is |P|² ≥ T·E1·E2, T = `stfThreshold` = 0.2 (stored as u10.10, 0.1999). With the full 23-bit values both sides need more than 50 bits.
So P, E1 and E2 are first shifted right by **one common amount**, chosen so that max(E1, E2) fits 18 bits (leading-one detector and barrel shifter).
Because |P| ≤ sqrt(E1·E2) (Cauchy-Schwarz), P fits as well, and both sides scale by the same factor, so the decision does not change apart from truncation.
Then |P|² < 2^35; multiplied by 2^10 it is below 2^45, and T·E1·E2 is below 2^44. A window whose E1 or E2 becomes 0 is not detected (zero-energy guard).
Block scaling also keeps weak signals accurate: a fixed truncation would lose them.

**Energy floor.** A window is also required to have E1 and E2 of at least `detMinPower` · L = 64 LSB² (mean sample power 1 LSB², 30 dB below
the nominal level at 8 bits). Without it, noise of a few ±1 LSB samples correlates by chance and is detected, and the same noise ahead of a
packet makes the receiver lock too early. With 400 records of 2000 noise samples per level (8 bits, levels -60 to 0 dB in 2 dB steps) there were
173 false alarms without a floor and none with it; with 100 packets per SNR, 14 were lost at 40 dB SNR without it and none with it.
The floating-point detector needs no floor. The price: a signal more than about 30 dB below the nominal level is not detected.

## 4. LTF and CP timing

rho = |c|² / (E_ref·E_x), where E_ref is the energy of the quantized reference (about 2^17.7). E_x is shifted right by 2s bits to get below 2^18,
and c by s bits, so rho is unchanged. A restoring divider (`fixed/ref/ref_divide.m`) returns 16 fraction bits.
A divider is needed because the decision uses rho(d) + rho(d+64), a sum of two ratios; it runs a few hundred times per packet.
The dividend |c|²·2^16 is below 2^52.

CP timing uses the same block shift and divider on the squared metric |P|²/(E1·E2). Its maximum is at the same offset as that of the square-root metric of `cp_timing`.

## 5. CFO compensation: one combined NCO

A first pass with the coarse word is needed anyway, because LTF timing and the fine estimate work on corrected samples.
For the data there were two choices:

| | second pass on the coarse output | **combined word on the original samples (chosen)** |
|---|---|---|
| roundings and table errors in the data path | 2 | 1 |
| stored samples | 11 bits | 8 bits |
| multiplier | one, reused | one, reused |

The combined word is `coarse word + fine word`. The fine angle is measured on samples rotated by the **applied** (rounded) coarse word,
so it must be added to that word, not to the unrounded coarse angle. Adding the angles instead leaves the coarse rounding error in the result.

`res.cfoCoarse` and `res.cfoTotal` are the frequencies the NCO really applies.

## 6. CFO accuracy against theory

These sweeps were run with the former settings (12 input bits, 12 amplitude bits, 16 iterations), one parameter changed at a time; bold marks
the present default. They show what each parameter costs alone.
30 clean packets, CFO uniform in ±500 kHz; error of `cfoTotal` in Hz. The floating-point receiver is exact here (below 1e-9 Hz).
The coarse error is removed by the fine stage, so the expected limit is the sum of:

- CORDIC: its angle bound (below) · fs / (2π·64)
- frequency word: fs / 2^(ncoPhaseBits+1)
- table truncation in the first pass: fs / (64 · 2^ncoTableBits)
- input and product quantization (no simple bound; see the input bits table)

| `cordicIter` | 6 | **8** | 10 | 12 | 14 | 16 | 20 |
|---|---|---|---|---|---|---|---|
| iteration term only, atan(2^-(N-1)) | 1554 | 389 | 97 | 24 | 6.1 | 1.5 | 0.1 |
| measured max | 1436 | 393 | 101 | 33 | 16 | 17 | 17 |

**CORDIC angle bound.** atan(2^-(N-1)) is only the error of stopping after N iterations. The finite words add to it:

- atan table: each entry is off by at most half an angle LSB, together N · π · 2^-24;
- data path (C = `cordicBits`): the normalized vector is at least 2^(C-4) long. The floor at the input turns it by at most sqrt 2 · 2^-(C-4) rad
  and each later iteration by at most 2^-(C-4) rad. An error can act twice (on the angle and on the next decisions), so the sum counts double.

Worst case: atan(2^-(N-1)) + N·π·2^-24 + 2·(N + 0.5)·2^-(C-4). For C = 20 the last term is 4.4e-4 rad at N = 14, far above what occurs,
because the floor errors partly cancel. Measured largest error over 2000 angles (rad):

| N | 12 | 14 | 16 | 20 |
|---|---|---|---|---|
| atan(2^-(N-1)) | 4.88e-4 | 1.22e-4 | 3.05e-5 | 1.9e-6 |
| measured, C = 20 | 5.0e-4 | 1.39e-4 | 5.7e-5 | 3.1e-5 |
| worst-case bound | 8.7e-4 | 5.7e-4 | 5.3e-4 | 6.3e-4 |

So the data path adds about 2e-5 to 3e-5 rad, which is visible from N = 14 on (3.2e-5 rad at N = 16 with C = 24, 4.4e-4 with C = 16).
At the default N = 8 the error is 7.8e-3 rad, up to 389 Hz on the fine estimate.

| `ncoPhaseBits` | 10 | 12 | 14 | 16 | 18 | 20 | **24** | 32 |
|---|---|---|---|---|---|---|---|---|
| bound fs/2^(N+1) | 9766 | 2441 | 610 | 153 | 38 | 9.5 | 0.6 | 0 |
| measured max | 9611 | 2429 | 602 | 155 | 42 | 13 | 17 | 14 |

| `ncoTableBits` | 6 | 8 | 10 | **12** | 14 |
|---|---|---|---|---|---|
| bound fs/(64·2^T) | 4883 | 1221 | 305 | 76 | 19 |
| measured max | 1245 | 97 | 23 | 17 | 12 |

| `ncoAmpBits` | 4 | 6 | **8** | 10 | 12 | 14 |
|---|---|---|---|---|---|---|
| rms / max | 694 / 2262 | 155 / 406 | 36 / 89 | 11 / 29 | 6.9 / 17 | 5.6 / 17 |

| `inputBits` | 4 | 6 | **8** | 10 | 12 | 14 | 16 |
|---|---|---|---|---|---|---|---|
| rms / max | 1087 / 2491 | 364 / 793 | 93 / 224 | 21 / 51 | 6.9 / 17 | 4.5 / 10 | 3.9 / 10 |

At the present defaults noise still dominates: at 20 dB the fixed-point rms error is within 8 % of the floating-point one (section 7).

## 7. Fixed against floating point

**Present defaults** (8/8/8 bits and iterations, floor, `rx_config` threshold 0.2, run 16, `pair`, `cpMode` 'first'), 12 Mbit/s, CFO 0, ±200, 500 kHz:

| SNR (dB), 200 packets each | decoded float / fixed | CFO rms error float / fixed (Hz) |
|---|---|---|
| 10 | 200 / 200 | 2060 / 2057 |
| 20 | 200 / 200 | 647 / 698 |

- SNR loss at packet error rate 10 % against floating point (12 and 54 Mbit/s, flat and medium, 600 packets per point,
  `results/decisions/s4.csv`): at most 0.09 dB, with no internal saturation and no input clip.
- Noise only, levels -60 to 0 dB in 1 dB steps, 6100 records of 2000 samples: no false alarm from either receiver.
- 200 packets at 20 to 60 dB SNR with up to 3000 samples of noise ahead: none lost by either.

The rest of this section was measured with the former settings (16 iterations, 12 amplitude bits, no floor, former `rx_config`):

Same noisy packets, 12 Mbit/s, 100 octets, flat channel, CFO 0, +200, -200, +500 kHz, 50 packets each (200 per row).
"Plateau differs" counts packets where the STF plateau start or end differs from `receiver`.

| SNR (dB) | input bits | decoded float / fixed | plateau differs | LTF or SIGNAL start differs | CFO rms error float / fixed (Hz) | CFO difference rms / max (Hz) | bit errors float / fixed (of 160000) |
|---|---|---|---|---|---|---|---|
| 10 | 6 | 200 / 200 | 121 | 0 | 1832 / 1894 | 329 / 946 | 0 / 0 |
| 10 | 8 | 200 / 200 | 33 | 0 | 1832 / 1844 | 87 / 202 | 0 / 0 |
| 10 | 10 | 200 / 200 | 9 | 0 | 1832 / 1833 | 21 / 70 | 0 / 0 |
| 10 | 12 | 200 / 200 | 5 | 0 | 1832 / 1832 | 7.6 / 27 | 0 / 0 |
| 20 | 6 | 200 / 200 | 92 | 0 | 579 / 635 | 348 / 930 | 0 / 0 |
| 20 | 8 | 200 / 200 | 27 | 0 | 579 / 584 | 81 / 214 | 0 / 0 |
| 20 | 10 | 200 / 200 | 5 | 0 | 579 / 577 | 20 / 79 | 0 / 0 |
| 20 | 12 | 200 / 200 | 1 | 0 | 579 / 579 | 8.8 / 34 | 0 / 0 |

BER is zero at 10 and 20 dB, so the loss is measured lower (same conditions, 200 packets per point, bit errors of 160000):

| SNR (dB) | float | 6 bits | 8 bits | 10 bits | 12 bits |
|---|---|---|---|---|---|
| 3 | 15034 | 16684 | 15365 | 15064 | 15035 |
| 5 | 1092 | 1548 | 1119 | 1085 | 1085 |

The 6-bit loss is caused by the input quantization, not by the synchronization: at 5 dB the **floating-point** receiver fed with the
6-bit samples makes 1526 errors (fixed: 1548). Errors come in bursts, so differences of a few percent are not significant.

- Input clips and other saturations: 0 in every row.
- Multipath `short`, `medium`, `long`, 20 dB, CFO 200 kHz, 30 packets each, 12 bits: 30/30 decoded by both, same LTF and SIGNAL starts.
- At the default words (8 input bits, 8 table bits, 8 CORDIC iterations) the LTF start is identical to `receiver`, but the SIGNAL start may
  differ by one sample: the CP metric uses one symbol, and late shifts are capped at the back-off, so the window stays in the CP. In the full run of
  `tests/system/test_fixed_receiver.m` this happened in 3 of 426 packets, all decoded without errors. With 12/12/16 it happened in 1 of 186,
  a clean packet where offsets 0 and +1 tie in floating point.
- Noise only (200 buffers of 2000 samples): no detections from either receiver. All-zero, 10-sample and empty inputs give `no_packet`.
- After `agc()` with `inputGain = 1` (20 dB, input amplitude ×0.01 to ×10, 30 packets each): all decoded without errors by both.
  For ×0.1 and above the converter counted 311 clips over 30 packets. These come from the AGC's first blocks, whose gain is still
  too high: the AGC clips to ±1.0, and +1.0 itself is one LSB above the largest s12.11 value.

## 8. Bit-exactness

Each fast block was compared with its `fi` reference at 6, 12 and 16 input bits, on random, saturating, full-scale (random signs, all -FS,
all +FS), weak-noise, packet and all-zero inputs: quantizer, correlator and moving sums, detection compare with and without the floor, CORDIC,
frequency word, NCO, LTF metric and divider, CP metric. 24 input sets and two clean LTF/CP cases: no mismatch.
`fi` is too slow for whole-receiver runs, so the chain that connects the blocks is not covered by this comparison; section 7 checks it.
NCO output saturation and accumulator overflow cannot be provoked by any input, so those branches are never exercised.

## 9. Time

About 11 ms per 100-octet packet for `receiver_fixed` against 9 ms for `receiver` (MATLAB R2025b, present defaults).
