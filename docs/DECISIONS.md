# Decision matrix: criteria, weights and scoring rules

Written before any comparison between the alternatives was run. Known at that time, from unit tests of the default
settings only: detection 100 % at 5, 10 and 20 dB and about 18 % at 0 dB (L = 64, threshold 0.3), and the CFO error
of the default estimators. Do not change weights or scales after
results are in; if something must change, record why here. The same content is in
`report/sections/11_decision_matrix.tex`.

## Rules

- Score 1 to 5 per criterion, total S = sum(weight x score), weights sum to 1.
- Hard requirements first: an alternative that cannot meet a requirement of the brief, or saturates in fixed point
  at the nominal input level, is rejected whatever its total.
- Totals closer than 0.25 are a tie: take the cheaper alternative and say so.
- Sensitivity: raise and lower each weight by half (rescale the others to sum 1) and report whether the winner changes.
- All alternatives of one decision use the same packets (same seeds), other settings at the `rx_config` defaults.
- Criteria measured at several conditions: average the failure rates, then score.

## Scales

| Scale | Measured quantity | 5 | 4 | 3 | 2 | 1 |
|---|---|---|---|---|---|---|
| A | failure rate minus the best, percentage points | <=0.5 | <=2 | <=5 | <=20 | >20 |
| B | cost / cheapest cost | <=1.25 | <=2 | <=3 | <=5 | >5 |
| C | RMS error / best RMS error | <=1.1 | <=1.5 | <=2 | <=4 | >4 |
| D | SNR loss at PER 10 % against the best, dB | <=0.25 | <=0.5 | <=1 | <=2 | >2 |

Cost = real multiplications per input sample plus stored complex samples, unless stated.

## D1 STF window L: 16, 32, 64, 128

| Criterion | Weight | Measurement |
|---|---|---|
| Missed detections | 0.35 | AWGN 0, 3, 6, 10 dB; scale A |
| False alarms | 0.25 | noise-only records of 2000 samples, >= 2000 records; scale A |
| Coarse CFO accuracy | 0.25 | RMS error at 10 dB; scale C |
| Cost | 0.15 | delay line and accumulator size; scale B |

## D2 Threshold (0.2, 0.3, 0.4, 0.5, 0.6) and run length (16, 32, 48)

| Criterion | Weight | Measurement |
|---|---|---|
| Missed detections | 0.40 | AWGN 0, 3, 6, 10 dB; scale A |
| False alarms | 0.40 | noise-only records as in D1; scale A |
| Multipath margin | 0.20 | missed detections on medium and long at 6 and 10 dB; scale A |

## D3 CFO method: coarse only, fine only, coarse then fine

| Criterion | Weight | Measurement |
|---|---|---|
| Accuracy | 0.40 | RMS error at 10 and 20 dB, CFO within 100 kHz (all methods in range); scale C |
| Capture range | 0.40 | 5: covers +-600 kHz; 3: covers +-233 kHz (20 ppm at both ends); 1: less |
| Cost | 0.20 | operations per packet; scale B |

## D4 LTF timing: single peak, pair 64 apart, first path

Timing failure = estimate error e outside `backoff - 16 + (Lh-1) <= e <= backoff` (Lh = channel length in taps).

| Criterion | Weight | Measurement |
|---|---|---|
| AWGN reliability | 0.35 | timing failures, flat, 0, 5, 10 dB; scale A |
| Multipath reliability | 0.45 | timing failures on short, medium, long at 10 and 20 dB; scale A |
| Cost | 0.20 | correlations and search logic; scale B |

## D5 CP timing: off, first (one symbol), multi (8 symbols)

| Criterion | Weight | Measurement |
|---|---|---|
| AWGN packet errors | 0.30 | PER, flat, 3, 6, 10 dB; scale A |
| Multipath packet errors | 0.30 | PER on short, medium, long at 15 and 25 dB; scale A |
| Recovery from a timing error | 0.20 | PER with the start given to this stage moved by -3 to +3 samples; scale A |
| Cost | 0.20 | 5: none; 3: one symbol; 2: eight symbols |

Note: the third criterion needs a small experiment hook (`receiver` has no option to shift the LTF result).

## D6 Equalizer: ZF, MMSE

| Criterion | Weight | Measurement |
|---|---|---|
| Error rate | 0.50 | SNR at PER 10 %, flat and multipath; scale D |
| Behaviour in deep fades | 0.25 | 5: |X| bounded as |H| -> 0; 2: unbounded but handled; 1: can give Inf/NaN |
| Cost | 0.25 | operations per subcarrier; scale B |

Known from algebra before any run: with the present demapper (it divides by g) and pilot weights (g/v), ZF and MMSE
give identical LLRs, so the error-rate row must tie. Say this openly.

## D7 Pilot phase tracking: on, off

| Criterion | Weight | Measurement |
|---|---|---|
| Packet errors, long packets | 0.45 | 1500 octets, 12 Mbit/s, medium, 20 dB, random CFO within 200 kHz; scale A |
| Packet errors, short packets | 0.20 | 100 octets at 6 and 10 dB; scale A |
| EVM | 0.15 | at 20 dB; 5: within 0.5 dB of best; 3: within 3 dB; 1: worse |
| Cost | 0.20 | 5: none; 3: four pilot products, one angle, 52 rotations per symbol |

## D8 Word lengths: input bits 6/8/10/12, NCO amplitude bits 8/10/12, CORDIC iterations 8/12/16

One parameter at a time, the others at default. A saturation at nominal input level rejects the alternative.

| Criterion | Weight | Measurement |
|---|---|---|
| Error rate loss | 0.45 | SNR loss against floating point at PER 10 %; scale D (float = best) |
| Sync accuracy | 0.25 | RMS CFO error against floating point at 20 dB; scale C |
| Hardware cost | 0.30 | product of multiplier widths, or CORDIC stage count; scale B |

## Changes after the criteria were fixed

- 2026-12-24, before any D8 result existed: the D8 rule "a saturation at the nominal input level rejects the alternative" now means saturation of an **internal** signal. Reason: an independent
  test found that the largest peak of some 6 Mbit/s packets reaches 1.045 times full scale at -12 dBFS, so the converter model can clip a single sample. That is a property of the OFDM peaks and
  the input level, it is the same for every word length, and the packet still decodes. The rule would have rejected all alternatives alike and decided nothing. The input clip count is reported instead.
- 2026-12-24, after the first results of D1 to D8. Criteria, weights and scales stay as they are and the first results stay in the report. They showed gaps in the test conditions, so these
  supplementary checks were written down before they were run:
  - **S1 (D8):** repeat the D8 comparison at 54 Mbit/s. The first run used only 12 Mbit/s, which needs about 5 dB SNR and cannot show quantization loss; the receiver must support all eight rates.
    The error-rate criterion then uses the larger of the two SNR losses.
  - **S2 (D1 and D2 together):** L = 32, 64 with threshold 0.2, 0.3 and run 16, 32 (8 combinations), same criteria as D2 plus the coarse CFO error, and at least 100 000 noise records, because the
    settings interact and no false alarm was seen for any of them. Also the packet error rate of the complete receiver at 6 Mbit/s, 0 to 4 dB: a packet that is detected but cannot be decoded gains nothing.
    Rule: score with the D2 weights; an alternative whose false-alarm upper bound is above 1e-3 per record is rejected; ties (0.25) go to the lower coarse CFO error.
  - **S3 (D4):** timing failures and packet errors with a channel whose strongest path is 4 samples after the first (pair against first path). If one of them has more than 2 percentage points more packet
    errors, the tie of D4 goes to the other.
  - D3, D5, D6 and D7 need nothing more. The tie in D5 goes to `first`, as the rule says.
  The defaults in `rx_config` and `fixed_config` are set once from these results, then all final BER curves are run with them.

## Final choices (2026-12-24, after S1 to S3)

| Setting | Old default | Final | Reason |
|---|---|---|---|
| `stfL`, `stfThreshold`, `stfMinRun` | 64, 0.3, 32 | 64, 0.2, 16 | S2: 4.6, tie with 32/0.2/32 broken by the lower CFO error; no false alarm in 100 000 noise records, longest noise run 8 |
| `ltfMethod` | firstpath | pair | D4 tie, cheaper; S3 did not separate them |
| `cpMode` | multi | first | D5 tie, cheaper |
| `equalizer`, `pilotTracking` | mmse, on | same | D6, D7 |
| `inputBits` | 12 | 8 | S1: 0.11 dB loss at 54 Mbit/s; 6 bits lose 0.71 dB |
| `ncoAmpBits`, `cordicIter` | 12, 16 | 8, 8 | D8 and S1 |

- S3 used a first path with 0.25 of the strongest path's power, below `ltfPathRatio` = 0.3, so `firstpath` could not find it either. With a strongest path 4 samples late both methods time on it, and at
  54 Mbit/s an error floor stays (packet error rate 0.24 at 35 dB). This is a limitation of the receiver; lower ratios were not tested.
- The three word lengths were varied one at a time. Check before the final runs: all three together at 54 Mbit/s, flat and medium. If the SNR loss at PER 10 % against floating point is above 0.5 dB on either,
  `inputBits` goes to 10.
