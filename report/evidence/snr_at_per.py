"""SNR at 10 % packet error rate from results/ber.csv, and a textbook check of the decoder.

Run: python snr_at_per.py   (output saved as snr_at_per.txt)
1. Linear interpolation of log10(PER) against SNR in dB between the two points around 10 %.
2. Union bound for soft decoding of the (133,171) code, QPSK, 1000 octets, ideal receiver,
   to compare with the 'ideal channel' column of check_snr_gap.txt.
"""
import csv, io, math, os

here = os.path.dirname(os.path.abspath(__file__))
lines = [l for l in open(os.path.join(here, '..', '..', 'results', 'ber.csv')) if not l.startswith('#')]
rows = list(csv.DictReader(io.StringIO(''.join(lines))))
for channel in ('flat', 'medium'):
    for mbps in (6, 9, 12, 18, 24, 36, 48, 54):
        pts = sorted((float(r['snrDb']), float(r['per'])) for r in rows
                     if r['channel'] == channel and int(r['mbps']) == mbps)
        for (s0, p0), (s1, p1) in zip(pts, pts[1:]):
            if p0 > 0.1 >= p1:
                p1 = max(p1, 0.5 / 500)
                snr = s0 + (s1 - s0) * (math.log10(p0) + 1) / (math.log10(p0) - math.log10(p1))
                print(f'{channel:6s} {mbps:2d} Mbit/s: {snr:.1f} dB')
                break

# distance spectrum of the K=7 (133,171) code: number of error events of weight d
events = {10: 11, 12: 38, 14: 193, 16: 1331}
bits = 16 + 8 * 1000 + 6
for es in (3, 4):
    g = 10 ** (es / 10)
    pe = sum(a * 0.5 * math.erfc(math.sqrt(d * g / 2)) for d, a in events.items())
    print(f'union bound, Es/N0 {es} dB: PER {1 - (1 - pe) ** bits:.3f}')

# 3. The same interpolation on the table of check_snr_gap.txt (Es/N0 per active subcarrier).
names = ['ideal channel', '2-symbol channel estimate', 'full receiver',
         'perfect sync, tracking on', 'perfect sync, tracking off']
table = []
for line in open(os.path.join(here, 'check_snr_gap.txt')):
    cells = [c.strip() for c in line.split('|')]
    if len(cells) == 6 and cells[0].isdigit():
        table.append([float(c) for c in cells])
for k, name in enumerate(names, start=1):
    for r0, r1 in zip(table, table[1:]):
        p0, p1 = r0[k], max(r1[k], 0.5 / 150)
        if p0 > 0.1 >= r1[k]:
            es = r0[0] + (r1[0] - r0[0]) * (math.log10(p0) + 1) / (math.log10(p0) - math.log10(p1))
            print(f'check_snr_gap, {name}: PER 10 % at Es/N0 {es:.1f} dB')
            break
