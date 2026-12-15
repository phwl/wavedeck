"""WaveDeck against Dire Wolf on the ten packets of the 15 December 2026 recording, through a simulated
FM channel with RF noise.

    python3 rf_sweep.py recording.wav packet-bench atest out.csv [seeds] [C/N dB ...]

recording.wav is the full ten-minute recording from the IC-705 (16 kHz) or the 25 s cut of it in
app/WaveDeckTests (give --cut); packet-bench is aprs-tests/c/packet-bench.c built; atest is Dire Wolf's.

For each packet, the stretch around it (segments.py) is sent through a simulated FM link:
  1. The recorded audio, which is the radio's de-emphasised output, is limited to 3.4 kHz and
     pre-emphasised again (6 dB per octave, 750 us), as a transmitter would.
  2. It frequency-modulates a carrier at 48 kHz (complex baseband) with 3 kHz peak deviation,
     scaled from the frame's own audio power. The carrier is on only while the station transmitted
     (CARRIERS in segments.py, with 5 ms ramps); before and after, there is noise alone, as with an
     open squelch.
  3. Complex white Gaussian noise is added at the given carrier-to-noise ratio, measured in the
     12 kHz bandwidth of the IF filter, and the IF filter (a 6 kHz low-pass at baseband) is applied.
  4. An FM discriminator takes the phase difference of successive samples; the result is reduced
     to 16 kHz, de-emphasised, limited to 3.4 kHz and written as 16-bit audio, as the radio delivers.
Without noise the chain returns the recorded audio, so all decoders see what they saw from the radio.
The ratio can be read as C/N0 = C/N + 40.8 dB-Hz, or, for a receiver noise figure of 5 dB, as a
signal of about C/N - 128 dBm (C/N - 21 dBuV) at the antenna; the noise figure is assumed.

A frame counts only if its bytes equal those of the clean decode; anything else decoded is a false
frame. Decoders: WaveDeck (with and without repair), Dire Wolf -P A+ (with and without -F 1).
"""
import csv, os, re, subprocess, sys, tempfile, wave
from multiprocessing import Pool
import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from segments import PACKETS, BEFORE, AFTER, CARRIERS

args = [a for a in sys.argv[1:] if a != "--cut"]
CUT = "--cut" in sys.argv
REC, PB, ATEST, OUT = args[:4]
SEEDS = int(args[4]) if len(args) > 4 else 20
LEVELS = [float(a) for a in args[5:]] or list(range(20, -1, -1))

FS, RF = 16000, 48000                  # audio rate, simulation rate
IF_BW = 12000                          # noise bandwidth of the IF filter, Hz
PEAK_DEV = 3000                        # peak deviation of the AFSK tones, Hz
TAU = 750e-6                           # pre- and de-emphasis time constant

w = wave.open(REC); assert w.getframerate() == FS
x = np.frombuffer(w.readframes(w.getnframes()), "<i2").astype(np.float64)
segs = []                              # (start, end, frame start, frame end, carrier on, carrier off) in samples
pos = 0
for (end, dur), (c_on, c_off) in zip(PACKETS, CARRIERS):
    a = int((end - dur - BEFORE) * FS); b = int((end + AFTER) * FS)
    if CUT:
        a, b = pos, pos + (b - a); pos = b
    f0 = a + int(BEFORE * FS); f1 = f0 + int(dur * FS)
    segs.append((a, b, f0, f1, f0 + int(c_on * FS), f1 + int(c_off * FS)))

A = np.exp(-1 / (FS * TAU))
AUDIO_LP = signal.butter(4, 3400, fs=FS, output="sos")
IF_TAPS = signal.firwin(129, IF_BW / 2, fs=RF)


def pre_emphasis(u):                    # exact inverse of the one-pole de-emphasis below
    return signal.lfilter([1, -A], [1 - A], u)


def de_emphasis(u):
    return signal.lfilter([1 - A], [1, -A], u)


def channel(seg, cnr_db, rng):
    """The audio of one stretch after the simulated FM link at the given C/N (None: no noise)."""
    a, b, f0, f1, c0, c1 = seg
    u = pre_emphasis(signal.sosfiltfilt(AUDIO_LP, x[a:b]))
    hz = PEAK_DEV / np.sqrt(2) / np.sqrt(np.mean(u[f0 - a:f1 - a] ** 2))     # Hz per unit of audio
    dev = signal.resample_poly(u * hz, RF // FS, 1)
    phase = 2 * np.pi * np.cumsum(dev) / RF
    env = np.zeros(len(dev)); r0, r1 = (c0 - a) * RF // FS, (c1 - a) * RF // FS
    env[r0:r1] = 1
    ramp = int(0.005 * RF); env[r0:r0 + ramp] = np.linspace(0, 1, ramp); env[r1 - ramp:r1] = np.linspace(1, 0, ramp)
    z = env * np.exp(1j * phase)
    if cnr_db is not None:              # noise power in the IF bandwidth = carrier / (C/N)
        sigma2 = (RF / IF_BW) / 10 ** (cnr_db / 10)
        z = z + np.sqrt(sigma2 / 2) * (rng.standard_normal(len(z)) + 1j * rng.standard_normal(len(z)))
    z = signal.lfilter(IF_TAPS, 1, z)
    z = np.concatenate([z[len(IF_TAPS) // 2:], np.zeros(len(IF_TAPS) // 2, complex)])   # remove the filter delay
    f = np.angle(z[1:] * np.conj(z[:-1])) * RF / (2 * np.pi)
    f = np.concatenate([[0.0], f])
    out = signal.sosfiltfilt(AUDIO_LP, de_emphasis(signal.resample_poly(f, 1, RF // FS)[:b - a]))
    return out / hz


def write(path, y):
    o = wave.open(path, "wb"); o.setnchannels(1); o.setsampwidth(2); o.setframerate(FS)
    o.writeframes(np.clip(np.round(y), -32768, 32767).astype("<i2").tobytes()); o.close()


HEXLINE = re.compile(r"^\s+[0-9a-f]{3}:  ((?:[0-9a-f]{2} )+)")


def frames(cmd):
    """Hex of every frame a decoder reports."""
    out = subprocess.run(cmd, capture_output=True, text=True, errors="replace").stdout
    if cmd[0] == PB:
        return [l.split()[-1] for l in out.splitlines() if " s p" in l]
    hexes, cur = [], None
    for line in out.splitlines():
        if line.startswith("DECODED"):
            if cur: hexes.append(cur)
            cur = ""
        elif cur is not None and (m := HEXLINE.match(line)):
            cur += m.group(1).replace(" ", "")
    if cur: hexes.append(cur)
    return hexes


NAMES = ["WaveDeck", "WaveDeck, no repair", "Dire Wolf A+", "Dire Wolf A+ -F 1"]


def decode_all(path):
    return {"WaveDeck": frames([PB, path, "-x"]), "WaveDeck, no repair": frames([PB, path, "-n", "-x"]),
            "Dire Wolf A+": frames([ATEST, "-P", "A+", "-h", path]),
            "Dire Wolf A+ -F 1": frames([ATEST, "-P", "A+", "-F", "1", "-h", path])}


def trial(job):
    level, seed = job
    rng = np.random.default_rng(1000 * int(round(level * 10)) + seed)
    fd, path = tempfile.mkstemp(suffix=".wav"); os.close(fd)
    write(path, np.concatenate([channel(s, level, rng) for s in segs]))
    got = decode_all(path); os.remove(path)
    return level, seed, {k: (len(set(v) & TRUTH), len([h for h in v if h not in TRUTH])) for k, v in got.items()}


# The truth: the frames decoded from the recorded stretches as they are.
fd, clean = tempfile.mkstemp(suffix=".wav"); os.close(fd)
write(clean, np.concatenate([x[s[0]:s[1]] for s in segs]))
TRUTH = set(frames([PB, clean, "-x"])); os.remove(clean)
assert len(TRUTH) == len(PACKETS), f"clean decode gave {len(TRUTH)} frames"

if __name__ == "__main__":
    fd, through = tempfile.mkstemp(suffix=".wav"); os.close(fd)   # the channel without noise
    write(through, np.concatenate([channel(s, None, None) for s in segs]))
    print("through the channel without noise:",
          ", ".join(f"{n} {len(set(v) & TRUTH)}" for n, v in decode_all(through).items()))
    os.remove(through)
    jobs = [(l, s) for l in LEVELS for s in range(SEEDS)]
    with Pool(os.cpu_count()) as pool:
        results = pool.map(trial, jobs)
    with open(OUT, "w", newline="") as f:
        out = csv.writer(f)
        out.writerow(["cnr_db", "seed"] + [c for n in NAMES for c in (f"{n} found", f"{n} false")])
        for level, seed, r in results:
            out.writerow([level, seed] + [v for n in NAMES for v in r[n]])
    print(f"{'C/N dB':>6} {'dBm':>6}  " + "  ".join(f"{n:>19}" for n in NAMES) + "   (per cent of frames; false frames)")
    for level in LEVELS:
        rs = [r for l, s, r in results if l == level]
        cells = []
        for n in NAMES:
            found = sum(r[n][0] for r in rs); false = sum(r[n][1] for r in rs)
            cells.append(f"{100 * found / (len(rs) * len(PACKETS)):6.1f}%" + (f" ({false} false)" if false else "").rjust(12))
        print(f"{level:6.1f} {level - 128.2:6.1f}  " + "  ".join(f"{c:>19}" for c in cells))
