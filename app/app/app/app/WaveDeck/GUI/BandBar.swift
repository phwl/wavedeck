// GUI LAYER
// Band buttons (the current band is highlighted), scrolling sideways when they do not all fit;
// and AudioControls, shown in the connection bar.

import SwiftUI

struct BandBar: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.profile.bands, id: \.self) { band in
                        Button(band.name) { store.selectBand(band) }
                            .buttonStyle(.bordered)
                            .tint(store.rig.band == band ? Color.accentColor : Color.gray)
                    }
                }
            }
            .disabled(!store.rig.isConnected)
        }
        .font(.callout)
        .padding(.horizontal)
        .padding(.vertical, 4)
    }
}

struct AudioControls: View {
    @ObservedObject var store: RadioStore

    var body: some View {
        HStack(spacing: 8) {
            Button {
                store.audioOn.toggle()
            } label: {
                Image(systemName: store.audioOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .frame(width: 22)
            }
            .buttonStyle(.bordered)
            .help(store.audioOn ? "Mute receive audio" : "Play receive audio")

            Slider(value: $store.volume, in: 0...1)
                .frame(width: 120)
                .disabled(!store.audioOn)
        }
    }
}
