#!/bin/sh
# Quick comparison: WaveDeck's packet receiver (c/packet-bench.c) on Tracks 1 to 4 of the WA8LMF
# TNC Test CD, at the CD's own rate and at the IC-705's two rates, 16 and 8 kHz. If Dire Wolf's
# atest is on the PATH (or given as ATEST=/path/to/atest), it is run on the same files.
#
#   sh scripts/run-tnc-test.sh /folder/with/TNC_Test01.wav ...      (run from aprs-tests)
#
# The tracks come from the CD image at wa8lmf.net/TNCtest: bchunk -w image.bin image.cue TNC_Test
# Needs a C compiler and ffmpeg. Converted files are kept in a temporary folder, removed after.
set -e
dir=${1:?usage: sh scripts/run-tnc-test.sh folder-with-TNC_Test0N.wav}
top=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cc -O2 -o "$work/packet-bench" "$top/c/packet-bench.c" -lm
atest=${ATEST:-$(command -v atest || true)}
dwc() { "$atest" "$@" 2>&1 | sed -n 's/^\([0-9]*\) packets decoded.*/\1/p'; }

printf '%-6s %-7s %9s' Track Rate WaveDeck
[ -n "$atest" ] && printf ' %10s %13s %18s' 'Dire Wolf' 'Dire Wolf A+' 'Dire Wolf A+ -F 1'
echo
for n in 1 2 3 4; do
    src="$dir/TNC_Test0$n.wav"
    [ -f "$src" ] || continue
    for rate in cd 16000 8000; do
        if [ $rate = cd ]; then f=$src; label=CD; else
            f="$work/t$n-$rate.wav"; label="$((rate / 1000)) kHz"
            ffmpeg -loglevel error -y -i "$src" -ac 1 -ar $rate -map_metadata -1 \
                -fflags +bitexact -flags:a +bitexact -c:a pcm_s16le "$f"
        fi
        printf '%-6s %-7s %9s' "$n" "$label" "$("$work/packet-bench" "$f" | head -1 | cut -d' ' -f1)"
        [ -n "$atest" ] && printf ' %10s %13s %18s' "$(dwc "$f")" "$(dwc -P A+ "$f")" "$(dwc -P A+ -F 1 "$f")"
        echo
    done
done
