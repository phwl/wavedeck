// RADIO CONTROL LAYER
// Received audio as the GUI sees it: mono samples in -1...1.

import Foundation

struct AudioBlock: Sendable {
    let samples: [Float]
    let sampleRate: Double
}
