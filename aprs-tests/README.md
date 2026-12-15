# APRS decoder tests

Tests of WaveDeck's APRS receiver (`app/WaveDeck/Packet`) on long recordings, outside Xcode:
a C copy of the receiver, a program for experiments built on it, the scripts that compare it
with Dire Wolf on the WA8LMF TNC Test CD, the Python models used while it was developed, and
the results. The receiver itself is described in Section 5.6.1 of `doc/MANUAL.md`, and these
results in Section 5.6.4.

```
aprs-tests/
  c/packet-bench.c           C copy of the app's receiver, step by step (frames decoded)
  c/packet-lab.c             the same receiver with the experiments (repair variants, bit clock, analyses)
  scripts/run-tnc-test.sh    quick comparison with Dire Wolf on Tracks 1 to 4
  scripts/reproduce.sh       every result below, written to results/
  scripts/convert-tracks.sh  WA8LMF CD image to WAV, with the 16 and 8 kHz copies
  scripts/build-atest.sh     builds Dire Wolf's atest with only a C compiler
  scripts/dw2truth.py        atest -h output to a list of frames (time and bytes)
  scripts/compare_frames.py  matches frames of WaveDeck and Dire Wolf by time
  scripts/make_noise.py      30 minutes of white noise, for false decodes
  python/                    development models of the receiver (slow; kept as used)
  results/                   benchmark, missed frames, clock variants and the check of repaired
                             frames (reproduce.sh also writes the parts, repair and noise files)
```

## Quick start

```
cc -O2 -o packet-bench c/packet-bench.c -lm
./packet-bench ../app/WaveDeckTests/aprs-ic705-vk2rhr-twist.wav            # 1 frame
./packet-bench ../app/WaveDeckTests/aprs-ic705-vk2rhr-twist.wav -g 0 -p raw  # a plain decoder: 0
```

`packet-bench` must be changed whenever the Swift receiver is: its counts on the three
recordings in `app/WaveDeckTests` (VK2RAG 1, VK2RHR twist 1, VK2RHR weak 2) are the check
that the two agree. Options: `-g` slicer gains in dB, `-p both|raw|bp` paths, `-k` bit-clock
gain, `-w` correlator window in ms, `-d` peak decay in s, `-n` no repair, `-v` list each frame
(R marks a frame first reported through repair).

`packet-lab` decodes exactly as the app does when given no option. Its options are listed at
the top of `c/packet-lab.c`: repair (`-r F T`, `-r 0 0` for none, `-s`, `-l K`, `-u`), bit-clock
variants (`-I`, `-H`, `-D`, `-L`/`-M`), the former 2 s duplicate rule (`-W 0`), the failures of
single slicers (`-a`) and the frame-by-frame comparison with a list of true frames (`-T`).

## The WA8LMF TNC Test CD

The CD (wa8lmf.net/TNCtest, about 530 MB, not included) is the usual benchmark for software
TNCs. Its audio is taken from a receiver's discriminator. Track 1 is 26 minutes of Los Angeles
APRS at rush hour; Track 2 the same with speaker-style de-emphasis; Track 3 one Mic-E packet
100 times; Track 4 about ten minutes of a mobile station 8 to 10 miles away; Tracks 5 to 7 a
tone pattern for alignment, with no frames; Track 8 the CD's documentation.

```
bchunk -w TNC_Test_Ver-1.1.bin TNC_Test_Ver-1.1.cue TNC_Test     # -> TNC_Test01.wav ...
git clone https://github.com/wb2osz/direwolf                       # Dire Wolf 1.8.2 was used
sh scripts/run-tnc-test.sh /folder/with/tracks                     # ATEST=... for Dire Wolf
DIREWOLF=/path/to/direwolf sh scripts/reproduce.sh /folder/with/tracks   # about 15 minutes
```

Dire Wolf (GPL version 2) is only run for comparison; none of its code is used in WaveDeck.

## Results, 15 December 2026

Frames decoded (`results/1-benchmark.txt`). WaveDeck is the app's receiver, which repairs a frame
that fails its check after a preamble by inverting one or two of its 12 least reliable tone
decisions (78 tries at most), keeping the result only if the addresses are call signs and it is
a UI frame with PID F0. "Without repair" is `packet-bench -n`.

| Track | Rate | Dire Wolf | Dire Wolf A+ | WaveDeck without repair | Dire Wolf A+ -F 1 | WaveDeck |
|---|---|---|---|---|---|---|
| 1, flat | 16 kHz | 1002 | 1015 | 1014 | 1032 | 1024 |
| 1 | 8 kHz | 978 | 1008 | 1011 | 1024 | 1026 |
| 2, de-emphasised | 16 kHz | 980 | 996 | 1005 | 1014 | 1019 |
| 2 | 8 kHz | 923 | 986 | 1005 | 1004 | 1015 |
| 3, one packet | 16, 8 kHz | 100 | 100 | 100 | 100 | 100 |
| 4, mobile | 16 kHz | 99 | 108 | 105 | 111 | 110 |
| 4 | 8 kHz | 98 | 105 | 103 | 110 | 110 |

- **Duplicates.** The receiver used to report equal frames within 2 s once. About 20 frames on
  each of Tracks 1 and 2 are sent twice back to back (17 by the digipeater W6SCE-10), and Dire
  Wolf counts both. The rule now merges only copies that end within half the frame's duration
  (the slicers that decode one transmission finish within a few bits of each other). The old
  receiver (2 s rule, no repair) decoded 994 / 991 (Track 1) and 985 / 985 (Track 2);
  `packet-lab -W 0 -r 0 0` reproduces it. No transmission is reported twice under the new rule.
- **Missed frames** (`results/4-missed-*.txt`, without repair). Of Dire Wolf A+'s frames, no
  WaveDeck slicer decodes 6, 5, 3 (Tracks 1, 2, 4 at 16 kHz) and 6, 0, 4 (8 kHz): 24 in all.
  Aligned with every slicer's tones, 21 of them had only one to three wrong tones in the best
  slicer, and 3 a clock slip. WaveDeck alone decodes 5, 14, 0 and 9, 19, 2.
- **Bit clock** (`results/2-clock-variants.txt`, without repair). Slips cause more than half
  of the failures of single slicers, but another slicer almost always decodes the frame.
  Interpolated crossings, hysteresis, glitch rejection and Dire Wolf's locked/searching gains
  change the count by at most four frames, in no consistent direction. The clock was not changed.
- **Parts.** One 0 dB slicer without the band-pass path decodes 984, 957 and 91 frames from
  Tracks 1, 2 and 4 at 16 kHz; the full receiver without repair adds 30, 48 and 14, nearly all
  through the band-pass path.
- **Repair** adds 10 to 14 frames per file on Tracks 1 and 2 and 5 to 7 on Track 4. Of 207
  repaired frames on the six files (`results/5-repair-check.txt`), 181 were also decoded by Dire
  Wolf A+ -F 1, and 21 more by the same text elsewhere or an NMEA checksum. Four of the other five
  are one Mic-E frame repaired to the same bytes from four versions of the audio; the last, a
  Track 4 beacon, fits its neighbours' positions but cannot be confirmed. No frame came from 30
  minutes of white noise at 16 or 8 kHz (about 15,000 repair attempts each). The UI/PID check
  changed none of these results; it is kept as a cheap safeguard.

## Python models (python/)

Development models, kept as they were used; they predate the change to the duplicate rule. The
receiver models are slow (minutes for a few seconds of audio), and the C copy replaced them.

| File | Purpose |
|---|---|
| tnc.py | Base model: tone correlators, bit clock, HDLC, FCS, modulator, frame builder |
| variants.py | Demodulator variants: gains, band-pass filters (`causal_bp` as in the app), two paths |
| offline.py | Offline tools: instantaneous frequency, frame finding, AX.25 printing |
| multi.py | Model of the receiver: `python3 multi.py file.wav -3,-1.5,0,1.5,3,4.5,6,7.5,9` |
| swifttest.py | Mirrors two Swift unit tests (noise, twist, two frames; no frames from noise) |
| flagscan.py, sweep5.py | Search for preambles and frames over gains and time ranges |
| repair.py, pkinspect.py | First repair experiment and inspection of single packets |
| dcd.py, busytest.py | Busy (DCD) detection model and test |
| aprs_check.py, run.py | Checks of APRS formatting (Mic-E example) and of the transmitter model |
