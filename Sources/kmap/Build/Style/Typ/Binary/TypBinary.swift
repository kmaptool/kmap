/// A compiled TYP, read back into its parts.
struct TypBinary {
    let codePage: Int
    let familyID: Int
    let productID: Int
    let polygons: [TypElement]
    let lines: [TypElement]
    let points: [TypElement]
    let drawOrder: [(code: Int, level: Int)]

    /// The elements that end exactly where the next one begins.
    var exactCount: Int { all.filter(\.exact).count }
    var all: [TypElement] { polygons + lines + points }

    func elements(_ kind: MapElementKind) -> [TypElement] {
        switch kind {
        case .polygon: return polygons
        case .line: return lines
        case .point: return points
        }
    }
}
