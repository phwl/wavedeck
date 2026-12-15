#!/bin/sh
# Builds Dire Wolf's atest (decodes recorded audio) with only a C compiler: no CMake, ALSA,
# gpsd or hamlib. Usage: sh build-atest.sh path/to/direwolf-source   -> ./atest
# The source is not included here (GPL version 2): git clone https://github.com/wb2osz/direwolf
# (the results were made with version 1.8.2).
set -e
src=${1:?usage: sh build-atest.sh path/to/direwolf-source}/src
ext=$(dirname "$src")/external
files="atest.c ais.c demod.c demod_afsk.c demod_psk.c demod_9600.c dsp.c fx25_extract.c
 fx25_encode.c fx25_init.c fx25_rec.c hdlc_rec.c hdlc_rec2.c il2p_codec.c il2p_scramble.c
 il2p_rec.c il2p_payload.c il2p_init.c il2p_header.c multi_modem.c rrbb.c fcs_calc.c ax25_pad.c
 ax25_pad2.c decode_aprs.c deviceid.c dwgpsnmea.c dwgps.c dwgpsd.c serial_port.c telemetry.c
 dtime_now.c latlong.c symbols.c tt_text.c textcolor.c"
set --
for f in $files; do set -- "$@" "$src/$f"; done
for f in "$ext"/geotranz/*.c; do set -- "$@" "$f"; done
# strlcpy and strlcat are in macOS and in glibc 2.38 and later; older Linux needs Dire Wolf's copies
if ! printf '#include <string.h>\nint main(void){char b[4];return (int)strlcpy(b,"x",4);}' |
        cc -x c -o /dev/null - 2>/dev/null; then
    set -- "$@" "$ext/misc/strlcpy.c" "$ext/misc/strlcat.c"
fi
cm="$src/../CMakeLists.txt"
v() { sed -n "s/^set(direwolf_VERSION_$1 \"\([0-9]*\)\")/\1/p" "$cm"; }
major=$(v MAJOR); minor=$(v MINOR); patch=$(v PATCH); ver=$major.$minor.$patch
cc -O2 -w -DMAJOR_VERSION=$major -DMINOR_VERSION=$minor -DPATCH_VERSION=$patch \
   -DIREWOLF_VERSION=\"$ver\" -I"$src" -I"$ext/misc" -I"$ext/geotranz" -o atest "$@" -lm -lpthread
echo "built ./atest (Dire Wolf $ver)"
