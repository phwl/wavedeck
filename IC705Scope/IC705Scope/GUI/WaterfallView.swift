// GUI LAYER
// Shows the waterfall image produced by WaterfallRenderer.

import SwiftUI

struct WaterfallView: View {
    let image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
            } else {
                ZStack {
                    Color.black
                    Text("Waterfall appears here once connected")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(CenterMarker())
    }
}
