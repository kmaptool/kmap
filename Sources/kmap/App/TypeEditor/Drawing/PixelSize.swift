import Foundation

/// A typed size: `20x20`, or 1 number for a square.
struct PixelSize {
    /// The largest that fits a terminal at 1 row per pixel. The format allows 255.
    static let mostSide = 99

    let width: Int
    let height: Int

    init?(_ text: String) {
        let sides = text.lowercased()
            .split(whereSeparator: { $0 == "x" || $0 == "×" || $0 == " " })
            .compactMap { Int($0) }
        guard let first = sides.first, sides.count <= 2 else { return nil }
        width = first
        height = sides.last ?? first
    }

    static var rule: String { t("up to %@", "\(mostSide)×\(mostSide)") }

    var isAllowed: Bool { (1...Self.mostSide).contains(width) && (1...Self.mostSide).contains(height) }
}
