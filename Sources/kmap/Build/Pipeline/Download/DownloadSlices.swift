import Foundation

/// Shared between regions by size, equally where any is unknown. A cached region has no share.
struct DownloadSlices {
    private let starts: [Double]

    private let widths: [Double]

    init(sizes: [Int64], served: Set<Int> = []) {
        let fetched = sizes.indices.filter { !served.contains($0) }
        let total = fetched.reduce(Int64(0)) { $0 + sizes[$1] }
        let sized = total > 0 && !fetched.contains { sizes[$0] <= 0 }
        widths = sizes.indices.map { index in
            guard !served.contains(index) else { return 0 }
            return sized ? Double(sizes[index]) / Double(total) : 1 / Double(max(1, fetched.count))
        }
        var start = 0.0
        starts = widths.map { width in
            defer { start += width }
            return start
        }
    }

    /// For this file and every byte after it, at this one's rate. Nil until settled.
    static func secondsLeft(ofFile left: Double, rate: Double, bytesAfter: Int64) -> Double? {
        guard left.isFinite, rate > 0 else { return nil }
        return left + Double(max(0, bytesAfter)) / rate
    }

    func fraction(region index: Int, at f: Double) -> Double {
        guard starts.indices.contains(index) else { return 0 }
        return starts[index] + widths[index] * min(1, max(0, f))
    }
}
