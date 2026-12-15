// GUI LAYER
//
// Filter selector drawn as passbands: each segment shows the filter's shape, as wide as its
// passband relative to the widest filter of the mode, so FIL1 to FIL3 read as wide to narrow
// at a glance, with the name written across the middle. The width is in the tooltip and for
// VoiceOver.

import SwiftUI

struct FilterWidthPicker: View {
    let filters: [Int]
    /// Width of each filter in Hz, nil where unknown (same order as `filters`).
    let widthsHz: [Int?]
    let selection: Int?
    let onSelect: (Int) -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 1) {
            ForEach(Array(filters.enumerated()), id: \.element) { index, filter in
                let selected = filter == selection
                Button { onSelect(filter) } label: {
                    PassbandShape(fraction: fraction(index))
                        .fill(selected ? Color.white.opacity(0.4) : Color.primary.opacity(0.28))
                        .frame(width: 38, height: 15)
                        .overlay {
                            Text("FIL\(filter)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .fixedSize()
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(selected ? Color.accentColor : Color.primary.opacity(0.12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(description(index))
                .accessibilityLabel(description(index))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .opacity(isEnabled ? 1 : 0.5)
        .fixedSize()
    }

    /// Width relative to the widest filter, at least 0.2 so the narrowest stays visible.
    /// Without widths, FIL1 to FIL3 are drawn at 1, 0.65 and 0.4.
    private func fraction(_ index: Int) -> CGFloat {
        let known = widthsHz.compactMap { $0 }
        guard known.count == widthsHz.count, let widest = known.max(), widest > 0,
              let width = widthsHz[index] else {
            return [1, 0.65, 0.4][min(index, 2)]
        }
        return max(0.2, CGFloat(width) / CGFloat(widest))
    }

    private func description(_ index: Int) -> String {
        let name = "FIL\(filters[index])"
        guard let width = widthsHz[index] else { return name }
        return "\(name), \(Self.widthText(width))"
    }

    /// "15 kHz", "2.4 kHz", "500 Hz".
    static func widthText(_ hz: Int) -> String {
        guard hz >= 1_000 else { return "\(hz) Hz" }
        let khz = Double(hz) / 1_000
        return khz == khz.rounded() ? "\(Int(khz)) kHz" : String(format: "%.1f kHz", khz)
    }
}

/// A passband: flat top with sloping skirts, centred, `fraction` of the full width, on a baseline.
struct PassbandShape: Shape {
    var fraction: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width * min(max(fraction, 0), 1)
        let skirt = min(width * 0.2, rect.height * 0.5)
        let left = rect.midX - width / 2
        path.move(to: CGPoint(x: left, y: rect.maxY))
        path.addLine(to: CGPoint(x: left + skirt, y: rect.minY))
        path.addLine(to: CGPoint(x: left + width - skirt, y: rect.minY))
        path.addLine(to: CGPoint(x: left + width, y: rect.maxY))
        path.closeSubpath()
        path.addRect(CGRect(x: rect.minX, y: rect.maxY - 1, width: rect.width, height: 1))   // baseline
        return path
    }
}
