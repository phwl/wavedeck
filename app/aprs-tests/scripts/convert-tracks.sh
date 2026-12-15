#!/bin/sh
# Turns the WA8LMF TNC Test CD image (wa8lmf.net/TNCtest) into WAV tracks, and makes the 16 and
# 8 kHz mono copies used here.   sh convert-tracks.sh TNC_Test_Ver-1.1.bin TNC_Test_Ver-1.1.cue
# Needs bchunk and ffmpeg (macOS: brew install bchunk ffmpeg).
set -e
bchunk -w "$1" "$2" TNC_Test
for n in 1 2; do for r in 16000 8000; do
    ffmpeg -loglevel error -y -i TNC_Test0$n.wav -ac 1 -ar $r -map_metadata -1 -fflags +bitexact \
        -flags:a +bitexact -c:a pcm_s16le t$n-$((r / 1000))k.wav
done; done
ls -l TNC_Test0[12].wav t[12]-*k.wav
