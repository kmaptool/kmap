import Foundation

/// Fits the zoom bands of a borrowed style to the levels of this build: `resolution 20-20` draws
/// nothing where they step from 21 to 19.
struct ZoomBandFit {
    let ladder: [Int]
    /// The numbers that the TYP of the style has a picture for.
    let pictures: [MapElementKind: Set<Int>]

    init(ladder: [Int], pictures: [MapElementKind: Set<Int>]) {
        self.ladder = ladder
        self.pictures = pictures
    }

    init(_ levels: LevelsProfile, pictures: [MapElementKind: Set<Int>]) {
        self.init(
            ladder: ZoomRungs(levels: levels.levels + "," + levels.overviewLevels).bits.sorted(),
            pictures: pictures
        )
    }

    func apply(to files: RuleFiles) throws -> Int {
        guard !ladder.isEmpty else { return 0 }
        var fitted = 0
        for kind in MapElementKind.allCases {
            try files.amend(kind.ruleFile) { text in
                let lines = reachingOut(text.components(separatedBy: "\n"), kind).map { line -> String in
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

    /// The coarsest stroke reaches as far out as its rule where the rule has no picture of its own, or
    /// a road would vanish zoomed out. The strokes stand above the rule with its condition, and the
    /// rule has no band.
    func reachingOut(_ lines: [String], _ kind: MapElementKind) -> [String] {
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
            let plain = lines[at..<end].filter { Self.plainResolution(of: $0) != nil }
            if let reach = plain.compactMap(Self.plainResolution).min(),
                !plain.contains(where: { Self.plainResolution(of: $0) == reach && hasPicture($0, kind) }),
                let coarsest = bands.min(by: { $0.band.low < $1.band.low }), reach < coarsest.band.low
            {
                out[coarsest.line] = ZoomBand(low: reach, high: coarsest.band.high).replacing(in: lines[coarsest.line])
            }
            at = end
        }
        return out
    }

    private func hasPicture(_ line: String, _ kind: MapElementKind) -> Bool {
        DefaultRuleLine(file: kind.ruleFile, text: line)?.number.map { pictures[kind]?.contains($0) == true } == true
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
