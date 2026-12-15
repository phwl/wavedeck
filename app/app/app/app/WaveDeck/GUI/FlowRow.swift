// GUI LAYER
// Layout helpers for the panels, so that every control stays on the screen at any width:
// iPad in portrait or landscape, with or without the Packet panel beside the controls, in
// Split View, or a Mac window of any size.
//
//   FlowRow       places its items left to right and starts a new line when the next item
//                 would not fit, like words in a paragraph. Each item is kept whole (an
//                 HStack of related controls is one item), so wide windows get one line and
//                 narrow ones several, and nothing is cut off at the edges.
//   narrowLayout  true when the main window is less than 1000 points wide (an iPad in
//                 portrait, or in landscape with the Packet panel open). Panels use it to
//                 put the frequency and the mode on a line of their own and to show menus instead of rows
//                 of segments.

import SwiftUI

struct FlowRow: Layout {
    var spacing: CGFloat = 16
    var lineSpacing: CGFloat = 4

    private struct Line {
        /// wrapped: the item was narrowed to the line, so it is offered exactly that size;
        /// otherwise it is offered no size at all and takes its natural one (offering exactly the
        /// natural size can come out a fraction too small and shorten text to "12.…").
        var items: [(index: Int, size: CGSize, wrapped: Bool)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = lines.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(lines.count - 1, 0))
        let widest = lines.map(\.width).max() ?? 0
        return CGSize(width: proposal.width.map { $0.isFinite ? $0 : widest } ?? widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for item in line.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y + (line.height - item.size.height) / 2),
                                           anchor: .topLeading,
                                           proposal: item.wrapped ? ProposedViewSize(item.size) : .unspecified)
                x += item.size.width + spacing
            }
            y += line.height + lineSpacing
        }
    }

    /// Items in lines no wider than `width` (an item wider than the whole line gets a line of
    /// its own and is offered the full width, so text in it can wrap).
    private func arrange(width: CGFloat, subviews: Subviews) -> [Line] {
        var lines = [Line()]
        for index in subviews.indices {
            let ideal = subviews[index].sizeThatFits(.unspecified)
            let wrapped = ideal.width > width
            let size = wrapped ? subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
            if !lines[lines.count - 1].items.isEmpty,
               lines[lines.count - 1].width + spacing + size.width > width {
                lines.append(Line())
            }
            var line = lines[lines.count - 1]
            line.width += (line.items.isEmpty ? 0 : spacing) + size.width
            line.height = max(line.height, size.height)
            line.items.append((index, size, wrapped))
            lines[lines.count - 1] = line
        }
        return lines
    }
}

private struct NarrowLayoutKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The main window is narrower than `narrowLayoutWidth`: see FlowRow.swift.
    var narrowLayout: Bool {
        get { self[NarrowLayoutKey.self] }
        set { self[NarrowLayoutKey.self] = newValue }
    }
}

/// Below this width (points) the panels use their compact arrangement.
let narrowLayoutWidth: CGFloat = 1000

extension View {
    /// Sets narrowLayout for this view's contents from the width it is given.
    func measuresNarrowLayout() -> some View {
        modifier(NarrowLayoutReader())
    }
}

private struct NarrowLayoutReader: ViewModifier {
    @State private var narrow = false

    func body(content: Content) -> some View {
        content
            .environment(\.narrowLayout, narrow)
            .background(
                GeometryReader { geometry in
                    Color.clear
                        .onAppear { narrow = geometry.size.width < narrowLayoutWidth }
                        .onChange(of: geometry.size.width) { _, width in
                            if (width < narrowLayoutWidth) != narrow { narrow = width < narrowLayoutWidth }
                        }
                })
    }
}
