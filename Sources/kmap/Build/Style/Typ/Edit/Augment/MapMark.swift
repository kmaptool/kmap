/// What kmap adds to the map itself. No other style draws it, so its picture goes into every TYP of
/// a build, and a source map is no evidence of its rule.
struct MapMark {
    static let ferrataEnd = MapMark(
        kind: .point,
        code: FerrataEndPass.code,
        tag: KmapTag.ferrataEnd,
        label: "Via ferrata",
        what: "the climber at the ends of a via ferrata"
    )
    /// The sections are in Assets/map-marks.txt.
    static let all = [
        MapMark(kind: .line, code: 0x0d, tag: KmapTag.repair, label: "Repaired link", what: "the repair link"),
        MapMark(
            kind: .point,
            code: 0x660b,
            tag: KmapTag.repair,
            label: "Repaired link",
            what: "the mark on a repair link"
        ),
        ferrataEnd
    ]

    let kind: MapElementKind
    let code: Int
    /// Of the objects with the mark.
    let tag: String
    /// Distinguishes a drawing of the mark from another one on the same number.
    let label: String
    let what: String

    /// Whether a rule draws a mark.
    static func isDrawn(by rule: String) -> Bool { all.contains { rule.contains($0.tag) } }

    /// Whether a TYP draws the mark, on its own number or on `code`. Any other section has another
    /// meaning, as 0x0d for a pedestrian street.
    func isDrawn(in source: TypSource, on code: Int? = nil) -> Bool {
        guard let section = source.section(kind, code ?? self.code) else { return false }
        return section.englishLabel == label || StylePort.isForOurNumbers(source)
    }
}
