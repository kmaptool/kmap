import Foundation

struct ZoomBand: Equatable {
    private static let pattern = "resolution [0-9]+-[0-9]+"

    var low: Int
    var high: Int

    init(low: Int, high: Int) {
        self.low = low
        self.high = high
    }

    init?(of line: String) {
        guard let found = line.range(of: Self.pattern, options: .regularExpression) else { return nil }
        let ends = line[found].dropFirst("resolution ".count).split(separator: "-").compactMap { Int($0) }
        guard ends.count == 2 else { return nil }
        self.init(low: ends[0], high: ends[1])
    }

    var text: String { "resolution \(low)-\(high)" }

    /// Whether it reaches further out, and as close.
    func isWider(than other: ZoomBand) -> Bool { low < other.low && high >= other.high }

    func joined(with other: ZoomBand) -> ZoomBand {
        ZoomBand(low: min(low, other.low), high: max(high, other.high))
    }

    func replacing(in line: String) -> String {
        guard let found = line.range(of: Self.pattern, options: .regularExpression) else { return line }
        return line.replacingCharacters(in: found, with: text)
    }
}
