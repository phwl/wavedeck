// GUI LAYER
// Lower edge, centre and upper edge frequencies under the waterfall.

import SwiftUI

struct FrequencyScale: View {
    let lowerHz: Int
    let upperHz: Int
    let outOfRange: Bool

    var body: some View {
        HStack {
            Text(Self.mhz(lowerHz))
            Spacer()
            Text(outOfRange ? "OUT OF RANGE" : Self.mhz((lowerHz + upperHz) / 2))
                .foregroundStyle(outOfRange ? Color.red : Color.primary)
            Spacer()
            Text(Self.mhz(upperHz))
        }
        .font(.system(.footnote, design: .monospaced))
        .padding(.horizontal)
        .padding(.vertical, 6)
        .background(.bar)
    }

    static func mhz(_ hz: Int) -> String {
        guard hz > 0 else { return "—" }
        return String(format: "%.3f MHz", Double(hz) / 1_000_000)
    }
}
