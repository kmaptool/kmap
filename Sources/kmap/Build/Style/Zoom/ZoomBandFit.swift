import Foundation

/// Fits the zoom bands of a borrowed style to the levels of this build: `resolution 20-20` draws
/// nothing where they step from 21 to 19.
struct ZoomBandFit {
    let ladder: [Int]

    init(ladder: [Int]) { self.ladder = ladder }

    init(_ levels: LevelsProfile) {
        ladder = ZoomRungs(levels: levels.levels + "," + levels.overviewLevels).bits.sorted()
    }

    func apply(to files: RuleFiles) throws -> Int {
        guard !ladder.isEmpty else { return 0 }
        var fitted = 0
        for file in RuleFiles.drawing {
            try files.amend(file) { text in
                let lines = Self.reachingOut(text.components(separatedBy: "\n")).map { line -> String in
                    guard let band = ZoomBand(of: line), let moved = moved(band) else { return line }
                    fitted += 1
                    return moved.replacing(in: line)
                }
                let was = text
                text = lines.joined(separator: "\n")
                return text != was
            }
        }
        return fitted
    }

    /// The coarsest stroke reaches as far out as its rule, or a road would vanish zoomed out. The
    /// strokes stand above the rule with its condition, and the rule has no band.
    static func reachingOut(_ lines: [String]) -> [String] {
        func condition(_ at: Int) -> String? {
            RuleText.code(of: lines[at]) == nil ? nil : RuleText.condition(of: lines[at])
        }
        var out = lines
        var at = 0
        while at < lines.count {
            var end = at + 1
            if let rule = condition(at) {
                while end < lines.count, lines[end].isEmpty || condition(end) == rule { end += 1 }
            }
            let bands = (at..<end).compactMap { line in ZoomBand(of: lines[line]).map { (line: line, band: $0) } }
            if let reach = lines[at..<end].compactMap(plainResolution).min(),
                let coarsest = bands.min(by: { $0.band.low < $1.band.low }), reach < coarsest.band.low
            {
                out[coarsest.line] = ZoomBand(low: reach, high: coarsest.band.high).replacing(in: lines[coarsest.line])
            }
            at = end
        }
        return out
    }

    private static func plainResolution(of line: String) -> Int? {
        guard ZoomBand(of: line) == nil, let found = line.range(of: "resolution [0-9]+", options: .regularExpression)
        else { return nil }
        return Int(line[found].dropFirst("resolution ".count))
    }

    /// Nil where the band holds a resolution of the ladder.
    private func moved(_ band: ZoomBand) -> ZoomBand? {
        guard !ladder.contains(where: { $0 >= band.low && $0 <= band.high }) else { return nil }
        let ends = [nearest(band.low), nearest(band.high)]
        return ZoomBand(low: ends.min() ?? band.low, high: ends.max() ?? band.high)
    }

    /// The coarser of 2 as near.
    private func nearest(_ value: Int) -> Int {
        ladder.min { (abs($0 - value), $0) < (abs($1 - value), $1) } ?? value
    }
}
