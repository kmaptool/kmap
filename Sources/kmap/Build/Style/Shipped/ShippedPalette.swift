import Foundation

/// A look kmap carries in the binary. Its TYP is written out for every build, so an edit does not
/// last.
struct ShippedPalette {
    static let all = [
        ShippedPalette(
            id: "osm-carto",
            name: "OpenStreetMap",
            summary: "the openstreetmap.org look — openstreetmap-carto's colours on kmap's"
                + " rule set",
            familyID: 6325,
            palette: StyleAssets.cartoPalette,
            points: StyleAssets.cartoPoints,
            graphics: StyleAssets.cartoGraphics
        ),
        ShippedPalette(
            id: "opentopomap",
            name: "OpenTopoMap",
            summary: "the opentopomap.org look — its own web style's colours and symbols"
                + " (© OpenTopoMap, CC-BY-SA)",
            familyID: 6326,
            palette: StyleAssets.otmPalette,
            points: StyleAssets.otmPoints,
            graphics: StyleAssets.otmGraphics,
            credit: "Style: OpenTopoMap, CC-BY-SA"
        ),
        ShippedPalette(
            id: "cyclosm",
            name: "CyclOSM",
            summary: "the CyclOSM look — an outdoor palette, warmer and quieter than"
                + " carto's (© CyclOSM, BSD-3-Clause; colours from Hydda, Apache 2.0)",
            familyID: 6327,
            palette: StyleAssets.cyclosmPalette,
            points: StyleAssets.cartoPoints,
            graphics: StyleAssets.cyclosmGraphics,
            credit: "Style: CyclOSM, BSD-3-Clause; colours from Hydda, Apache 2.0"
        ),
        ShippedPalette(
            id: "liberty-topo",
            name: "OSM Liberty Topo",
            summary: "a minimal topographic look — quiet ground, orange roads, contour"
                + " browns (© OSM Liberty Topo, BSD; © OpenMapTiles, CC-BY 4.0)",
            familyID: 6328,
            palette: StyleAssets.libertyTopoPalette,
            points: StyleAssets.libertyTopoPoints,
            graphics: StyleAssets.libertyTopoGraphics,
            credit: "Style: OSM Liberty Topo, BSD/CC-BY 3.0; (c) OpenMapTiles, CC-BY 4.0"
        )
    ]

    private static let made = Locked<[String: (inputs: [String], text: String)]>([:])

    let id: String
    let name: String
    let summary: String
    let familyID: Int
    let palette: String
    let points: String
    var graphics = ""
    /// Asked for by the licence, in every map.
    var credit = ""

    var typURL: URL { Paths.styles.appendingPathComponent("\(id).typ.txt") }

    static func with(id: String) -> ShippedPalette? { all.first { $0.id == id } }

    func typText() throws -> String {
        let inputs = [palette, points, graphics, String(familyID)]
        if let made = Self.made.withLock({ $0[id] }), made.inputs == inputs { return made.text }
        let text = TypGenerator.text(
            from: try StylePalette.read(palette),
            familyID: familyID,
            points: points,
            graphics: graphics
        )
        Self.made.withLock { $0[id] = (inputs, text) }
        return text
    }

    func writeTyp() throws {
        let text = try typText()
        guard (try? String(contentsOf: typURL, encoding: .utf8)) != text else { return }
        Paths.ensure(Paths.styles)
        try FileTools.write(text, to: typURL)
    }
}
