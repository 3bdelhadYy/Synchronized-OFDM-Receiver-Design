# Automatic gain control (bonus)

Files: `agc/agc_config.m` (settings), `agc/agc.m` (the loop). The AGC runs before the receiver:

```matlab
[y, gainDb] = agc(x, agc_config());
res = receiver(y, rx_config(), ofdm_params());

fx = fixed_config();
fx.inputGain = 1;                 % the AGC already did the analog scaling
res = receiver_fixed(y, rx_config(), ofdm_params(), fx);
```

## Level definition

**0 dBFS means mean(|x|^2) = 1: the complex RMS equals the full scale of 1 that I and Q each have separately.**
A complex tone `exp(j w n)` is 0 dBFS; each of its components then has an RMS 3 dB below full scale.
`receiver_fixed` quantizes I and Q separately with full scale ±1, so on an AGC output it must be called with `fx.inputGain = 1`.
The default `inputGain` scales the unscaled transmitter output instead, and would scale an AGC output twice.

## How it works

**Power estimate.** Mean of |y|^2 over blocks of 16 samples, measured after the gain and the clipping, as a converter would see it.
16 samples is one STF period, so all STF blocks have the same signal power. The input level is this value minus the gain, in dB.

**Gain update.** `error = target - measured` in dB, `gain = gain + mu * error`, limited to -20 ... +50 dB, with mu = 1.
The gain is constant within a block and depends only on earlier blocks (causal).
If more than 25 % of the I/Q values of a block are clipped, the true level is unknown, so the gain drops by at least 24 dB.
A small constant inside the logarithm keeps zero input finite; the gain then goes to its upper limit.

**Freeze and release.** The loop has two states. `refDb` is the input level the gain was set for.

| Event (one block) | Action |
|---|---|
| Level above `refDb` + 6 dB (+ 3 dB if the block is heavily clipped) | A signal arrived: adapt for 3 blocks, then freeze |
| Frozen, 4 blocks in a row below `refDb` - 6 dB | The packet ended: adapt for 3 blocks, then freeze |
| Frozen, smaller rise | Gain unchanged; `refDb` follows by at most 1 dB per block |
| Frozen, anything else | Nothing changes |

The gain must not change after the LTF, because the channel estimate from the LTF includes the gain, and every data symbol must see the same one.

The lower threshold for a clipped block is needed because clipping caps the measured level. With 6 dB for every block, 1 of 22400 packets
was missed: the gain had been set on a quiet noise block, the rise looked smaller than 6 dB, and the packet stayed 14 dB above the target.

The third row matters at low SNR. A packet less than about 10 dB above the noise may not trigger.
Without this row, a strong block of its data could trigger in the middle of the packet: in a first version this changed the gain after
the LTF in 87 to 122 of 200 packets at 0 to 2 dB SNR. With the row there were none in the low-SNR test below.

## Target level: -12 dBFS

- OFDM is a sum of 52 subcarriers, so I and Q are nearly Gaussian and have high peaks.
- At -12 dBFS the RMS of I or Q is 0.178, which is 15 dB below full scale (5.6 standard deviations). Clipping probability per component is about 2e-8.
- The margin also covers the measurement error and, in part, a weak packet that keeps the gain set on the noise.
- Quantization noise for B bits is about 6.02 B - 10.3 dB below the signal: 50 dB at 10 bits, far below the channel noise at 20 dB SNR.

**Comparison with the fixed-point setting.** `docs/FIXED_POINT.md` section 1 and `fixed_config` place the simulator signal at -12 dBFS
with the same definition of dBFS, so the two levels agree: no difference. Its measured input SQNR (clean 54 Mbit/s) shows what the choice costs:
the best level is -9 dBFS at 8 bits (40.4 dB against 38.0 dB at -12 dBFS) and -10 to -11 dBFS at 12 bits (within 2 dB of -12).
The AGC target keeps that headroom for gain error.

**Gain limits.** A packet at -60 dBFS needs +48 dB and one at 0 dBFS needs -12 dB; the limits -20 and +50 dB cover this with some margin.
The upper limit stops the loop from amplifying a silent input without bound.

## Stability and settling time

For a constant input level L and no clipping, the measured level is L + G[k]. With the error e[k] = T - L - G[k]:

```
G[k+1] = G[k] + mu * e[k]   =>   e[k+1] = (1 - mu) * e[k]
```

The loop is stable for 0 < mu < 2. There is no extra delay in the loop, because the gain is constant over the measured block.
To come within d dB of the target takes about `ln(|e0|/d) / -ln|1-mu|` blocks. mu = 1 needs one block (16 samples).
Clipping hides part of the error and adds blocks.

Measured samples until the gain is within 1 dB (STF signal, initial gain 0 dB, freeze delayed to observe the loop):

| Input level (dBFS) | Initial error (dB) | mu = 0.5 predicted | mu = 0.5 measured | mu = 1 measured |
|---|---|---|---|---|
| -60 | 48 | 96 | 96 | 16 |
| -40 | 28 | 80 | 80 | 16 |
| -20 | 8 | 48 to 64 (exactly 1 dB after 48) | 64 | 16 |
| 0 | -12 | 64 | 64 | 32 (first block clips) |

mu = 1 is used because the STF block power has no random part apart from noise.

## Measured results

20 dB SNR unless stated. "Last change" is counted from the packet start or the level step. The STF is 160 samples long.

**Packet after noise.** Noise 20 dB below the packet; -60 to 0 dBFS in 10 dB steps; all 16 positions of the packet start within a block;
200 payload and noise records each (22400 packets of 100 octets). "Last change" is the number of samples from the packet start to the first
sample with the final gain, counting a change of any size.

Worst case from the algorithm: block 1 holds the first packet sample, at position `off` (0 to 15) in it. The gain computed from block k
applies from 16 k - `off` samples after the packet start. An acquisition is 3 updates, from the block r that (re)started it, so

```
last change = 16 (r + 2) - off
```

| r | When | Last change |
|---|---|---|
| 1 | Block 1 triggers and no later block triggers again | 48 - off |
| 2 | Block 1 holds too little of the packet to trigger, or block 2 is again above the threshold because block 1 was partly filled or clipped | 64 - off |
| 3 | The same happens once more | 80 - off |

So at most **80 samples**. This was also the measured maximum of (last change + `off`). The longest last change was 72 samples
(per level, -60 to 0 dBFS: 53, 53, 71, 72, 71, 72, 72). An earlier version of this document said 38 samples: its
script counted only steps above 0.5 dB, while the later updates are small corrections of the noise in one block.
Steps above 1 dB ended by sample 40, and after sample 48 no step was larger than 0.91 dB.

From the LTF to the packet end the gain variation was 0 dB, the output level was within -0.60 ... +0.64 dB of the target, and nothing clipped.

**STF and detector.** The gain is final within half of the 160-sample STF, and the detector, which needs 32 consecutive values of a metric
spanning 80 samples, found every packet (shortest plateau 107 samples at 20 dB SNR, but only 32 to 33, the minimum, in some runs at 35 dB and above).

**Other SNRs** (8, 10, 12, 16, 25 and 35 dB, 960 packets each): the 80-sample bound held except at 10 dB, where the trigger is marginal and
can come a few blocks late (last change up to 102 samples, still before the LTF). Longer packets (500 octets, SNR 2 to 20 dB,
-50, -30 and -10 dBFS, 480 per SNR) showed no gain change after the LTF start.

**Level steps** (STF signal, no noise):

| Step (dBFS) | Gain (dB) | Last change (samples) |
|---|---|---|
| -40 to -20 | 28 to 8 | 65 |
| -20 to -40 | 8 to 28 | 81 |
| -50 to 0 | 38 to -12 | 65 |
| 0 to -50 | -12 to 38 | 97 |
| -30 to -27, -30 to -33 | 18, unchanged | none (below 6 dB) |

**Zero, noise only, limits.** Zero input: output zero, gain 50 dB, all values finite. Zero followed by 0 dBFS: settled 64 samples after the onset.
An input of +60 dB gives the lower limit -20 dB. Noise only at -40 and -15 dBFS: constant gain (28 and 2.8 dB), output at -12 dBFS.
At -90 dBFS: constant 50 dB. In 200 noise-only buffers of 4000 samples the detector fired 0 times, with and without AGC.

**Receiver with a 10-bit converter**, 100 packets of 100 octets per point, CFO up to ±200 kHz. Successful packets out of 100,
"without" (input straight into the converter) / "with AGC" into `receiver`. The last column is the range with AGC into `receiver_fixed`
(`inputBits` = 10, `inputGain` = 1).

| Level (dBFS) | 12 Mbit/s, flat | 36 Mbit/s, flat | 12 Mbit/s, medium multipath | `receiver_fixed` with AGC |
|---|---|---|---|---|
| -70 | 0 / 100 | 0 / 100 | 0 / 100 | 100 |
| -60 | 0 / 100 | 0 / 100 | 0 / 100 | 100 |
| -50 | 100 / 100 | 22 / 100 | 100 / 100 | 100 |
| -40 to -10 | 100 / 100 | 100 / 100 | 100 / 100 | 100 |
| 0 | 100 / 100 | 66 / 100 | 100 / 100 | 100 |
| +10 | 92 / 100 | 0 / 100 | 11 / 100 | 100 |

Without AGC, weak packets are lost in quantization and strong ones are clipped.

**Low SNR**, 6 Mbit/s, 500 octets, -30 dBFS, 100 packets per point, SNR 0 to 8, 10, 12 and 20 dB:
no gain change after the LTF start at any point, and packet success within 1 packet of the receiver fed with the unquantized channel output (no AGC).

**Two packets in one buffer** (levels 0 / -40, -40 / 0, -20 / -23, -20 / -30 dBFS; gaps of 100 and 400 samples):
the second packet was received 50 out of 50 times in all eight cases.

## Limitations

- While frozen, level changes below 6 dB are ignored, and a rise slower than 1 dB per block is followed by the reference without a gain change.
- A weaker packet is only measured again after at least 64 quiet samples (802.11a leaves 320 between a packet and its reply).
- Below about 10 dB SNR a packet can keep the gain set on the noise, up to 11 dB above the target, and clip. At -50, -30 and -10 dBFS
  (180 packets per point) 12 Mbit/s lost nothing from this at 7 to 11 dB SNR; 24 Mbit/s at 9 dB decoded 103 against 108 without AGC.
- Not modelled: the delay and settling of an analog variable-gain amplifier, DC offset, IQ imbalance. The AGC itself is floating point.
