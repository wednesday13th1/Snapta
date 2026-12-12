import Foundation

/// Transient layout proposals (keyboard, sheet, window resize) must never become invalid frames.
enum LayoutMetrics {
    static func length(_ value: CGFloat) -> CGFloat { value.isFinite ? max(0, value) : 0 }
    static func size(_ value: CGSize) -> CGSize { CGSize(width: length(value.width), height: length(value.height)) }

    static func patternGrid(size: CGSize, radius: CGFloat) -> (rows: ClosedRange<Int>, columns: ClosedRange<Int>)? {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0,
              radius.isFinite, radius > 0 else { return nil }
        // Bound decorative work before converting floating-point proposals to Int.
        let rows = Int(min(512, size.height / (radius * 0.72))) + 2
        let columns = Int(min(512, size.width / (radius * 2))) + 1
        return (-1...rows, -1...columns)
    }
}
