#!/usr/bin/env python3
"""Compares the frames decoded by Dire Wolf's atest with those of packet-bench / packet-lab.

  python3 compare_frames.py atest-output.txt wavedeck-frames.txt

atest-output.txt: the output of `atest [-P A+] [-F 1] file.wav`.
wavedeck-frames.txt: the output of `packet-bench file.wav -v` (or packet-lab ... -v).
Frames are matched by time (within 0.4 s). Prints the frames decoded by one decoder only,
the stations behind the frames that WaveDeck missed, and, for frames repaired by
packet-lab (marked R), whether Dire Wolf decoded the same source and information.
"""
import re, sys, collections

def read_dw(path):
    frames, cur = [], None
    for line in open(path, encoding='latin-1'):
        line = re.sub(r'\x1b\[[0-9;]*m', '', line)
        m = re.match(r'DECODED\[\d+\] (\d+):([\d.]+) (.*?) audio level', line)
        if m:
            cur = [int(m[1]) * 60 + float(m[2]), m[3].replace('Digipeater ', ''), '', '']
            frames.append(cur); continue
        m = re.match(r'\[[\d.]+\]\s*([^>]+)>[^:]*:(.*)', line)
        if m and cur is not None and not cur[2]:
            cur[2] = m[1].strip(); cur[3] = re.sub(r'<0x..>', '.', m[2])[:15]
    return frames

def read_wd(path):
    frames = []
    for line in open(path):
        m = re.match(r'\s*([\d.]+) s p(\d) g(\S+) (?:([R-]) )?(\S+)>(\S+)(?: \|(.*))?', line)
        if m:
            frames.append((float(m[1]), m[4] == 'R', re.sub(r'-0$', '', m[5]), (m[7] or '')[:15]))
    return frames

dw, wd = read_dw(sys.argv[1]), read_wd(sys.argv[2])
near = lambda t, lst: [x for x in lst if abs(x[0] - t) < 0.4]
dw_only = [d for d in dw if not near(d[0], wd)]
wd_only = [w for w in wd if not near(w[0], dw)]
print(f'Dire Wolf {len(dw)} frames, WaveDeck {len(wd)}: Dire Wolf only {len(dw_only)}, WaveDeck only {len(wd_only)}')
total = collections.Counter(d[1] for d in dw); missed = collections.Counter(d[1] for d in dw_only)
print('Frames decoded by Dire Wolf only, by the station heard (the digipeater if relayed):')
for k, v in missed.most_common():
    print(f'  {k:28} {v:3} of {total[k]}')
rep = [w for w in wd if w[1]]
if rep:
    ok = [w for w in rep if any(abs(w[0] - d[0]) < 1.5 and w[2] == d[2] and w[3][:10] == d[3][:10] for d in dw)]
    print(f'Repaired frames {len(rep)}, confirmed by Dire Wolf (same source and information) {len(ok)}:')
    for w in rep:
        if w not in ok:
            print(f'  not confirmed {w[0]:7.1f} s {w[2]} |{w[3]}|  Dire Wolf near: {[(d[2], d[3]) for d in dw if abs(d[0] - w[0]) < 1.5]}')
