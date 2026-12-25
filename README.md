# Synchronized OFDM Receiver Design

A synchronized receiver for the OFDM physical layer of IEEE 802.11a, written in MATLAB. It finds a
packet in a noisy signal, corrects the frequency offset and timing, equalizes the channel and recovers
the data, for all eight data rates from 6 to 54 Mbit/s.

Course project for CIE 478, Advanced Wireless Communication Systems, Fall 2026, by Abdelhady Mohamed,
Youssef Allam and Aml Tarek.

![The interface, showing the packet detection metric](report/figures/gui_stages.png)

## What it includes

- **Receiver:** packet detection, coarse and fine frequency offset correction, packet and symbol
  timing, channel estimation, equalization, pilot phase tracking, soft demapping and Viterbi decoding.
- **Fixed-point version** of the synchronization, with 8-bit input samples.
- **Automatic gain control** in front of the receiver.
- **Transmitter and channel models:** noise, frequency offset, timing offset and multipath.
- **Tests:** 119 unit tests and 37 system tests.
- **Decision matrix:** eight design choices compared by experiment.
- **Graphical interface** to try all of this without writing code.

The synchronization algorithms are our own code. The FFT, convolutional encoder and Viterbi decoder come
from MATLAB.

## How it works

One simulated packet, followed through the transmitter, the channel and the nine receiver stages:

![Block diagram of the whole process, with the signals of one packet](docs/block_diagram.png)

## Requirements

- MATLAB (we used R2025b)
- Communications Toolbox
- Fixed-Point Designer, only for the tests that compare the fixed-point code with a reference model

## How to run

In MATLAB, open the project folder and add its folders to the path:

```matlab
setup
```

Open the interface:

```matlab
ofdm_gui
```

Send one packet and look at the result:

```matlab
out = simulate_link(struct('mbps',24,'channel','medium','snrDb',22,'cfoHz',200e3));
out.res.status      % 'ok' if the packet was received
out.m               % errors and signal quality
```

Run the tests:

```matlab
run_tests('all','quick')    % shorter check
run_tests('all','full')     % complete version, takes much longer
```

Repeat the final experiments. This takes a long time and overwrites the files in `results/` and
`report/figures/`:

```matlab
run_experiments
```

## Main results

SNR needed for a 10 % packet error rate, with 1000-octet packets:

| Mbit/s | 6 | 9 | 12 | 18 | 24 | 36 | 48 | 54 |
|---|---|---|---|---|---|---|---|---|
| Flat channel (dB) | 3.5 | 4.4 | 6.7 | 8.7 | 11.4 | 14.6 | 18.4 | 19.9 |
| Medium multipath (dB) | – | – | 8.3 | – | 13.2 | – | – | 21.9 |

- All 119 unit tests and 37 system tests pass.
- No packet was missed from 2 dB up (1000 packets at each SNR), and 20,000 noise recordings gave no
  false alarm.
- The fixed-point version needs at most 0.09 dB more SNR than floating point.
- With gain control and a 10-bit converter, every test packet was received from -70 to +10 dBFS.

## Known limitations

- Packet detection is unreliable below about 0 dB.
- Frequency offsets beyond ±625 kHz cannot be corrected.
- If the strongest path arrives 4 samples after the first one, 24 % of 54 Mbit/s packets are still
  wrong at 35 dB.
- The receiver is about 4 dB from ideal decoding at 12 Mbit/s, mainly because of the channel estimate
  and the pilot phase tracking.
- Sampling clock offset is not modelled.

## Folders

| Folder | Contents |
|---|---|
| `rx/` | Receiver, one function per stage; `receiver.m` runs them all |
| `tx/`, `channel/` | Transmitter and channel models |
| `fixed/` | Fixed-point synchronization and its reference model |
| `agc/` | Automatic gain control |
| `config/` | System parameters and receiver settings |
| `gui/` | Graphical interface |
| `tests/` | Unit and system tests |
| `experiments/`, `results/` | Experiment scripts and their results |
| `docs/` | Design decisions, fixed-point formats, gain control and module interfaces |
| `report/`, `report_short/` | LaTeX source of the full and the short report |

## Reference

IEEE Std 802.11a-1999. The standard itself is not included here.
