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
  scripts/segments.py        where the ten packets of the unit-test recording lie
  scripts/rf_sweep.py        WaveDeck and Dire Wolf on those packets through an FM link with RF noise
  python/                    development models of the receiver (slow; kept as used)
  results/                   benchmark, missed frames, clock variants, the check of repaired
                             frames and the RF noise sweep (reproduce.sh also writes the parts,
                             repair and noise files)
```

## Quick start

```
cc -O2 -o packet-bench c/packet-bench.c -lm
./packet-bench ../app/WaveDeckTests/aprs-ic705-20261215.wav           # 10 frames
./packet-bench ../app/WaveDeckTests/aprs-ic705-20261215.wav -n        # without repair: 8
```

`packet-bench` must be changed whenever the Swift receiver is: its count on the recording in
`app/WaveDeckTests` (145.175 MHz at 16 kHz on 15 December 2026, cut to the 25 s around its
ten packets by `scripts/segments.py`: 10 frames, 8 without repair, and 10 at 8 kHz) is the
check that the two agree. Options: `-g` slicer gains in
dB, `-p both|raw|bp` paths, `-k` bit-clock gain, `-w` correlator window in ms, `-d` peak decay
in s, `-n` no repair, `-v` list each frame (R marks a frame first reported through repair).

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
decisions (78 tries at most), keeping the result only if the addresses are call signs, it is a
UI frame with PID F0, and its information field holds only APRS characters (Dire Wolf's sanity
test). "Without repair" is `packet-bench -n`.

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
  minutes of white noise at 16 or 8 kHz (about 15,000 repair attempts each). The UI/PID and
  character checks changed none of these results.

## RF noise, 15 December 2026

`scripts/rf_sweep.py` sends the stretch around each of the ten packets of the unit-test
recording through a simulated FM link: the recorded audio is pre-emphasised again, modulates a
carrier with 3 kHz peak deviation only while the station was transmitting (`CARRIERS` in
`segments.py`), receives complex white noise at a set carrier-to-noise ratio in a 12 kHz IF
bandwidth, and is demodulated by a discriminator, de-emphasised and delivered at 16 kHz as the
radio does. Without noise the link returns the recorded audio (10, 8, 9 and 10 frames, as below
at high C/N). Each decoder's exact frames are counted, 40 noise seeds per level, 400 packets per
point (`results/6-rf-sweep.txt`).

| C/N | about | WaveDeck | WaveDeck, no repair | Dire Wolf A+ | Dire Wolf A+ -F 1 |
|---|---|---|---|---|---|
| 12 dB | -116 dBm | 99.5% | 87.5% | 88.5% | 96.8% |
| 10 dB | -118 dBm | 98.2% | 85.8% | 87.5% | 95.0% |
| 9 dB | -119 dBm | 97.2% | 79.2% | 79.5% | 91.0% |
| 8.5 dB | -120 dBm | 91.8% | 67.2% | 72.2% | 87.5% |
| 8 dB | -120 dBm | 84.2% | 51.8% | 55.2% | 78.5% |
| 7.5 dB | -121 dBm | 67.8% | 31.0% | 35.0% | 60.0% |
| 7 dB | -121 dBm | 42.5% | 16.2% | 18.8% | 38.5% |
| 6.5 dB | -122 dBm | 24.0% | 5.2% | 5.5% | 18.2% |
| 6 dB | -122 dBm | 7.5% | 0.8% | 1.5% | 5.8% |

The FM threshold makes the fall-off steep: from nearly all packets to almost none in about 4 dB.
Half of them are decoded at about 7.2 dB C/N by WaveDeck, 7.3 dB by Dire Wolf A+ -F 1, 7.9 dB by
Dire Wolf A+ and 8.0 dB by WaveDeck without repair: WaveDeck needs about 0.7 dB less than A+, and
is level with Dire Wolf's repair at that point but ahead of it above (98% against 95% at 10 dB),
where Dire Wolf does not recover one of the packets as often. In 8,400 packets, the false frames
were 2 for WaveDeck, 1 for WaveDeck without repair, none for Dire Wolf A+ and 6 for Dire Wolf A+
-F 1, all below 9 dB. The dBm column assumes a receiver noise figure of 5 dB.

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
