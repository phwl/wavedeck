// RADIO CONTROL LAYER
//
// Stepping through a list of choices with wrap-round: modes, filters, preamp levels,
// AGC speeds, duplex settings.

extension Array where Element: Equatable {

    /// The item `step` places after `current` (negative: before), wrapping round at either end.
    /// If `current` is unknown or not in the list, the first item (or the last, stepping back).
    /// nil only for an empty list.
    func cycled(after current: Element?, by step: Int = 1) -> Element? {
        guard !isEmpty else { return nil }
        guard let current, let index = firstIndex(of: current) else {
            return step >= 0 ? first : last
        }
        let n = count
        return self[((index + step) % n + n) % n]
    }
}
