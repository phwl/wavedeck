// RADIO CONTROL LAYER
// Received audio as the GUI sees it: mono samples in -1...1.

import Foundation

struct AudioBlock: Sendable {
    let samples: [Float]
    let sampleRate: Double
    /// Received audio only: packets lost on the network (filled with silence) and packets that
    /// came too late to be used, counted since the connection was made.
    var lostPackets = 0
    var latePackets = 0
}
