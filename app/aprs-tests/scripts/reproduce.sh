#!/bin/sh
# Reproduces every result in ../README.md and writes them to results/.
#
#   DIREWOLF=/path/to/direwolf-source sh scripts/reproduce.sh /folder/with/tracks   (from aprs-tests)
#   ATEST=/path/to/atest              sh scripts/reproduce.sh /folder/with/tracks   (atest already built)
#
# The folder holds TNC_Test01.wav to TNC_Test04.wav, the audio tracks of the WA8LMF TNC Test CD
# (wa8lmf.net/TNCtest; bchunk -w image.bin image.cue TNC_Test). They are converted to mono at
# 16 and 8 kHz, the rates of the IC-705. Needs a C compiler, ffmpeg, Python 3 with NumPy, and
# Dire Wolf 1.8.2 (github.com/wb2osz/direwolf), whose atest is used as the reference. About
# 15 minutes on one core, most of it Dire Wolf at the CD rate.
set -e
d=${1:?usage: sh scripts/reproduce.sh folder-with-TNC_Test0N.wav}
top=$(cd "$(dirname "$0")/.." && pwd); out="$top/results"; bin=$(mktemp -d); mkdir -p "$out"
trap 'rm -rf "$bin"' EXIT
cc -O2 -o "$bin/pb" "$top/c/packet-bench.c" -lm
cc -O2 -o "$bin/pl" "$top/c/packet-lab.c" -lm
if [ -n "$ATEST" ]; then at=$ATEST; else
    (cd "$bin" && sh "$top/scripts/build-atest.sh" "${DIREWOLF:?set DIREWOLF or ATEST}" >/dev/null); at="$bin/atest"; fi
pb="$bin/pb"; pl="$bin/pl"
count() { "$@" 2>&1 | head -1 | cut -d' ' -f1; }
dwc() { "$at" "$@" 2>&1 | sed -n 's/^\([0-9]*\) packets decoded.*/\1/p'; }

for n in 1 2 3 4; do
    [ -f "$d/TNC_Test0$n.wav" ] || continue
    ln -sf "$d/TNC_Test0$n.wav" "$bin/t$n-cd.wav"
    for r in 16000 8000; do
        ffmpeg -loglevel error -y -i "$d/TNC_Test0$n.wav" -ac 1 -ar $r -map_metadata -1 -fflags +bitexact \
            -flags:a +bitexact -c:a pcm_s16le "$bin/t$n-$((r / 1000))k.wav"
    done
done
T() { echo "$bin/$1.wav"; }

{ echo "1. Frames decoded. WaveDeck: the app's receiver, with repair of up to 2 tones; no repair: -r 0 0;"
  echo "   before: the receiver before 15 December 2026 (2 s duplicate rule, no repair); repair 3: up to 3 tones"
  printf '%-9s %8s %10s %7s %9s %10s %9s %10s\n' File WaveDeck 'no repair' before 'repair 3' 'Dire Wolf' 'DW A+' 'DW A+ -F 1'
  for n in 1 2 3 4; do for r in cd 16k 8k; do
      f=$(T t$n-$r); [ -e "$f" ] || continue
      printf '%-9s %8s %10s %7s %9s %10s %9s %10s\n' t$n-$r "$(count $pb $f)" "$(count $pb $f -n)" "$(count $pl $f -W 0 -r 0 0)" \
          "$(count $pl $f -r 3 300)" "$(dwc $f)" "$(dwc -P A+ $f)" "$(dwc -P A+ -F 1 $f)"
  done; done
} | tee "$out/1-benchmark.txt"

FILES="t1-16k t2-16k t1-8k t2-8k t4-16k t4-8k"
run() { label=$1; shift; printf '%-40s' "$label"; for t in $FILES; do printf '%7s' "$(count "$@" $(T $t))"; done; echo; }
hdr() { printf '%-40s' "$1"; for t in $FILES; do printf '%7s' $t; done; echo; }
{ hdr "2. What each part adds (without repair)"
  run "one 0 dB slicer, unfiltered" $pb -n -g 0 -p raw
  run "one 0 dB slicer, both paths" $pb -n -g 0
  run "nine slicers, unfiltered only" $pb -n -p raw
  run "nine slicers, band-pass only" $pb -n -p bp
  run "nine slicers, both paths" $pb -n
  run "eleven slicers, -6 to +9 dB" $pb -n -g -6,-4.5,-3,-1.5,0,1.5,3,4.5,6,7.5,9
  run "WaveDeck, with repair" $pb
  echo; hdr "3. Constants and bit-clock variants (without repair)"
  run "WaveDeck without repair" $pl -r 0 0
  run "bit-clock gain 0.25 (now 0.3)" $pl -r 0 0 -k 0.25
  run "peak decay 1 s (now 0.5 s)" $pl -r 0 0 -d 1
  run "correlator window 1.0 ms (now 1.125)" $pl -r 0 0 -w 1.0
  run "interpolated zero crossings" $pl -r 0 0 -I
  run "hysteresis 0.1 on clock edges" $pl -r 0 0 -H 0.1
  run "glitch rejection 0.2 bit" $pl -r 0 0 -D 0.2
  run "gain 0.26 locked, 0.5 searching (preamble)" $pl -r 0 0 -M 1 -L 0.26 0.5
  run "gain 0.26 locked, 0.5 searching (edge DCD)" $pl -r 0 0 -M 2 -L 0.26 0.5
  echo; hdr "4. Repair"
  run "no repair" $pl -r 0 0
  run "1 tone flip (12 tries)" $pl -r 1 12
  run "up to 2 tone flips (78 tries, the app)" $pl -r 2 78
  run "up to 2, without the UI check" $pl -r 2 78 -u
  run "up to 3 tone flips (300 tries)" $pl -r 3 300
  run "up to 3, with single-bit flips" $pl -s -r 3 300
  run "up to 3, with slips at 24 tones" $pl -r 3 300 -l 24
} | tee "$out/2-parts-clock-repair.txt"

python3 "$top/scripts/make_noise.py" "$bin/noise30.wav"
{ echo "5. False decodes in 30 minutes of white noise at 16 kHz"
  printf 'WaveDeck: '; $pb "$bin/noise30.wav" | head -1
  printf 'WaveDeck without repair: '; $pb "$bin/noise30.wav" -n | head -1
  printf 'WaveDeck with repair (3 flips, slips): '; $pl "$bin/noise30.wav" -r 3 300 -l 24 | head -1
  printf 'Dire Wolf A+ -F 1: '; dwc -P A+ -F 1 "$bin/noise30.wav"
} | tee "$out/3-noise.txt"

for t in $FILES; do
    "$at" -P A+ -h $(T $t) > "$bin/dw-$t.txt" 2>&1
    python3 "$top/scripts/dw2truth.py" "$bin/dw-$t.txt" > "$bin/truth-$t.txt"
    { echo "6. $t: WaveDeck without repair against the frames of Dire Wolf A+ (missed frames aligned with every slicer)"
      $pl $(T $t) -r 0 0 -T "$bin/truth-$t.txt" | grep -v "first found by slicer"
      echo; echo "7. $t: failures of single slicers on frames that another slicer decoded"
      $pl $(T $t) -r 0 0 -a | sed -n '/failed segments/,/6 errors/p'
    } > "$out/4-missed-$t.txt"
    "$at" -P A+ -F 1 $(T $t) > "$bin/dwf-$t.txt" 2>&1
    $pl $(T $t) -r 3 300 -v > "$bin/rep-$t.txt"
    { echo "8. $t: repaired frames (3 flips) checked against Dire Wolf A+ -F 1"
      python3 "$top/scripts/compare_frames.py" "$bin/dwf-$t.txt" "$bin/rep-$t.txt" | sed -n '/^Repaired/,$p'
    } > "$out/5-repair-check-$t.txt"
    echo "$t done"
done
