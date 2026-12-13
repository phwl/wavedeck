#!/bin/sh
# Checks that each layer only uses the layer directly below it.
# Run from the project folder:  sh scripts/check-layers.sh
#
#   GUI -> Radio -> CIV -> Transport
#   GUI -> Packet    (the TNC and APRS: pure computation on audio samples and frames)
#
# Exceptions (by design):
#   - GUI/RadioStore.swift creates the IcomNetworkLink (the one wiring point).
#   - Plain value types from CIV/RadioTypes.swift (OperatingMode, ScopeMode)
#     may be used by any layer above CIV.

cd "$(dirname "$0")/../WaveDeck" || exit 1
status=0

check() {   # check <folder> <forbidden regex> <description> [file to skip]
    hits=$(grep -rnE "$2" "$1" --include='*.swift' | grep -v '^\s*//' | grep -vE ':[0-9]+:\s*//' )
    if [ -n "$4" ]; then hits=$(printf '%s\n' "$hits" | grep -v "$4"); fi
    hits=$(printf '%s\n' "$hits" | sed '/^$/d')
    if [ -n "$hits" ]; then
        echo "✗ $3"; printf '%s\n' "$hits" | sed 's/^/    /'; status=1
    else
        echo "✓ $3"
    fi
}

check Transport 'CIVFrame|CIVCodec|CIVCode|RadioCommand|RadioMessage|OperatingMode|RadioController|RigState|RigProfile|CommandQueue|ScopeSweep|AudioBlock|\bBand\b|BandMemory|import AVFoundation|SwiftUI|ObservableObject' \
      "Transport knows nothing above it"
check CIV 'Icom[A-Z]|RadioLink|LinkState|LinkAudio|RadioController|RigState|RigProfile|CommandQueue|ScopeSweep|AudioBlock|\bBand\b|import Network|import AVFoundation|SwiftUI|ObservableObject' \
      "CIV codec knows nothing about transport, radio control or GUI"
check Radio 'Icom[A-Z]|import Network|import AVFoundation|SwiftUI|ObservableObject|@Published' \
      "Radio control uses only the RadioLink interface and the CIV codec"
check Packet 'Icom[A-Z]|RadioLink|LinkState|LinkAudio|CIVFrame|CIVCodec|CIVCode|RadioCommand|RadioMessage|RadioController|RigState|RigProfile|CommandQueue|AudioBlock|import Network|import AVFoundation|SwiftUI|ObservableObject' \
      "Packet layer knows nothing about transport, radio control or GUI"
check GUI 'IcomPacket|IcomUDPStream|RadioLink|LinkState|LinkAudio|CIVFrame|CIVCodec|CIVCode|RadioCommand|RadioMessage|CommandQueue|ScopeAssembler|ScopeWavePart|import Network' \
      "GUI uses only the radio control layer"
check GUI 'IcomNetworkLink' "Only RadioStore wires in the transport" 'GUI/RadioStore.swift'

exit $status
