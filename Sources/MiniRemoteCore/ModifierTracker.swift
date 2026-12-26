import RoyalVNCKit

/// Tracks which modifier keys the mini believes are held down, so that none gets stuck
/// (for example ⌘ after switching to another app on this Mac).
public struct ModifierTracker {
    public struct Change: Equatable {
        public let key: VNCKeyCode
        public let isDown: Bool
    }

    // Device-dependent (left/right) bits, then the generic bit, from IOKit's IOLLEvent.h.
    private static let table: [(key: VNCKeyCode, device: UInt, generic: UInt, isLeft: Bool)] = [
        (.shift, 0x2, 1 << 17, true), (.rightShift, 0x4, 1 << 17, false),
        (.control, 0x1, 1 << 18, true), (.rightControl, 0x2000, 1 << 18, false),
        (.option, 0x20, 1 << 19, true), (.rightOption, 0x40, 1 << 19, false),
        (.command, 0x8, 1 << 20, true), (.rightCommand, 0x10, 1 << 20, false),
    ]

    private var held = Set<Int>()

    public init() {}

    /// Compares the flags of an event with what was sent before and returns the difference.
    public mutating func update(flags: UInt) -> [Change] {
        var changes: [Change] = []
        for (index, entry) in Self.table.enumerated() {
            var isDown = flags & entry.generic != 0 && flags & entry.device != 0
            if entry.isLeft, flags & entry.generic != 0 {
                // Synthetic events may carry no left/right information: treat them as left.
                let anySide = Self.table.filter { $0.generic == entry.generic }.reduce(UInt(0)) { $0 | $1.device }
                if flags & anySide == 0 { isDown = true }
            }
            if isDown != held.contains(index) {
                changes.append(Change(key: entry.key, isDown: isDown))
                if isDown { held.insert(index) } else { held.remove(index) }
            }
        }
        return changes
    }

    public mutating func releaseAll() -> [Change] {
        defer { held.removeAll() }
        return held.sorted().map { Change(key: Self.table[$0].key, isDown: false) }
    }
}
