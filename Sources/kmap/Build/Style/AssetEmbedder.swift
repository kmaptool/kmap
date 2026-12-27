import Foundation

/// Embeds the text files of `Assets/` in `StyleAssets.swift`, which is committed: this runs only
/// after an asset is edited. No TYP is embedded, as it is the cartography of others and belongs in
/// the user's library.
enum AssetEmbedder {
    /// Relative to a working copy. Constants, as a wrong path would leave a 2nd StyleAssets.swift,
    /// which SwiftPM refuses with "multiple producers".
    static let defaultRoot = "Assets"
    static let defaultOutput = "Sources/kmap/Build/Style/StyleAssets.swift"

    struct Asset {
        let property: String
        let doc: [String]
        let path: String
    }

    static let assets: [Asset] = [
        Asset(
            property: "contourLinesMetric",
            doc: ["/// Replaces mkgmap's stock `inc/contour_lines`, which labels contours in feet."],
            path: "mkgmap/contour_lines"
        ),
        Asset(
            property: "iconRedirects",
            doc: [
                "/// Kinds that the default style of mkgmap splits over several codes, put on 1 code, so",
                "/// that 1 thing has 1 icon. See Assets/mkgmap/redirects.txt."
            ],
            path: "mkgmap/redirects.txt"
        ),
        Asset(
            property: "cartoPalette",
            doc: [
                "/// The openstreetmap.org look as a palette table: openstreetmap-carto's colours",
                "/// (CC0) against the type codes kmap's rules emit. The TYP is generated from it",
                "/// at build time. See Assets/styles/osm-carto/PROVENANCE.md."
            ],
            path: "styles/osm-carto/palette.txt"
        ),
        Asset(
            property: "cartoGraphics",
            doc: [
                "/// Bitmap sections for the carto style: its dashes, cliff teeth and fill",
                "/// patterns, drawn from openstreetmap-carto's own values and symbols (CC0).",
                "/// See Assets/styles/osm-carto/PROVENANCE.md."
            ],
            path: "styles/osm-carto/graphics.txt"
        ),
        Asset(
            property: "otmPalette",
            doc: [
                "/// The OpenTopoMap look as a palette table: colours read from its own web (raster)",
                "/// style ((c) OpenTopoMap, CC-BY-SA) at z16, against the type codes kmap's rules",
                "/// emit. See Assets/styles/opentopomap/PROVENANCE.md."
            ],
            path: "styles/opentopomap/palette.txt"
        ),
        Asset(
            property: "otmGraphics",
            doc: [
                "/// Bitmap sections for the OpenTopoMap style: its dashes, cliff teeth and",
                "/// fill patterns, drawn from its own values and images.",
                "/// See Assets/styles/opentopomap/PROVENANCE.md."
            ],
            path: "styles/opentopomap/graphics.txt"
        ),
        Asset(
            property: "otmPoints",
            doc: [
                "/// POI icon sections for the OpenTopoMap style: its own symbols, else",
                "/// openstreetmap-carto's, Maki or Temaki (CC0), drawn at 20 px with a soft",
                "/// edge in its colours. See Assets/styles/opentopomap/points.txt."
            ],
            path: "styles/opentopomap/points.txt"
        ),
        Asset(
            property: "cyclosmPalette",
            doc: [
                "/// The CyclOSM look as a palette table: its colours (BSD-3-Clause; palette.mss",
                "/// credited to Hydda, Apache 2.0) against the type codes kmap's rules emit.",
                "/// See Assets/styles/cyclosm/PROVENANCE.md and LICENSE.md."
            ],
            path: "styles/cyclosm/palette.txt"
        ),
        Asset(
            property: "cyclosmGraphics",
            doc: [
                "/// Bitmap sections for the CyclOSM style: its dashes, cliff teeth and fill",
                "/// patterns, drawn from its own values and images.",
                "/// See Assets/styles/cyclosm/PROVENANCE.md."
            ],
            path: "styles/cyclosm/graphics.txt"
        ),
        Asset(
            property: "libertyTopoPalette",
            doc: [
                "/// The OSM Liberty Topo look as a palette table: colours read from its style",
                "/// JSON (BSD-3-Clause; look and feel CC-BY 3.0; schema (c) OpenMapTiles,",
                "/// CC-BY 4.0). See Assets/styles/liberty-topo/PROVENANCE.md."
            ],
            path: "styles/liberty-topo/palette.txt"
        ),
        Asset(
            property: "libertyTopoGraphics",
            doc: [
                "/// Bitmap sections for the OSM Liberty Topo style: its dashes, rail ties and",
                "/// pedestrian area pattern, drawn from its style JSON and sprite.",
                "/// See Assets/styles/liberty-topo/PROVENANCE.md."
            ],
            path: "styles/liberty-topo/graphics.txt"
        ),
        Asset(
            property: "libertyTopoPoints",
            doc: [
                "/// POI icon sections for the OSM Liberty Topo style: OSM Liberty's Maki markers,",
                "/// and its ring around a Maki, Temaki or carto glyph (all CC0) where it has none,",
                "/// as 16 px TYP bitmaps, with disc and glyph inverted at night.",
                "/// See Assets/styles/liberty-topo/points.txt."
            ],
            path: "styles/liberty-topo/points.txt"
        ),
        Asset(
            property: "cartoPoints",
            doc: [
                "/// POI icon sections for the carto and CyclOSM styles: openstreetmap-carto's",
                "/// symbols, else Maki or Temaki (all CC0), drawn at 20 px with a soft edge,",
                "/// appended verbatim to the generated TYP.",
                "/// See Assets/styles/osm-carto/points.txt for how they were made."
            ],
            path: "styles/osm-carto/points.txt"
        ),
        Asset(
            property: "hideableCatalogue",
            doc: [
                "/// The features that can be left off the map, made from the rules of mkgmap by",
                "/// `kmap hideable`. See Assets/hideable.txt."
            ],
            path: "hideable.txt"
        ),
        Asset(
            property: "styleWords",
            doc: [
                "/// The words of kmap on the map, in both label languages: labels for unnamed",
                "/// objects and notes to the names of others. See Assets/style-words.txt."
            ],
            path: "style-words.txt"
        ),
        Asset(
            property: "hideableRussianNames",
            doc: [
                "/// Russian names for the hide catalogue. By id, as the English names come from",
                "/// the values of mkgmap and may change. See Assets/hideable-ru.txt."
            ],
            path: "hideable-ru.txt"
        ),
        Asset(
            property: "defaultNameTranslations",
            doc: [
                "/// Russian for the English default_name that the stock rules of mkgmap give to",
                "/// unnamed objects. See Assets/default-names-ru.txt."
            ],
            path: "default-names-ru.txt"
        ),
        Asset(
            property: "russianLabels",
            doc: [
                "/// Russian labels for objects without a name in OSM. See Assets/labels-ru.txt."
            ],
            path: "labels-ru.txt"
        ),
        Asset(
            property: "russianSports",
            doc: [
                "/// Russian names of OSM sport values, from the iD editor's preset schema (ISC).",
                "/// See Assets/sport-ru.txt and NOTICE.md."
            ],
            path: "sport-ru.txt"
        ),
        Asset(
            property: "garminTypes",
            doc: [
                "/// The usual meanings of Garmin types, shown for codes without a rule. See",
                "/// Assets/garmin-types.txt."
            ],
            path: "garmin-types.txt"
        ),
        Asset(
            property: "typeNames",
            doc: [
                "/// The English and Russian names of the types in every shipped TYP. See",
                "/// Assets/styles/type-names.txt."
            ],
            path: "styles/type-names.txt"
        ),
        Asset(
            property: "mapMarks",
            doc: [
                "/// kmap's own marks, added to whatever TYP a build uses. See Assets/map-marks.txt."
            ],
            path: "map-marks.txt"
        )
    ]

    /// The only payload that is not a file.
    static let styleInfo = """
        summary: kmap base rule set

        version=1

        description {
        mkgmap's default tag mapping, with contour lines relabelled in metres.
        kmap pairs this rule set with a TYP file, which is what actually decides
        how the map looks on the device.
        }
        """

    enum Trouble: Error, CustomStringConvertible, LocalizedError {
        case missing(String)
        /// A payload with the closing delimiter would end its literal early.
        case wouldEscape(String)

        var description: String {
            switch self {
            case .missing(let path): return "missing asset: \(path)"
            case .wouldEscape(let path):
                return "\(path) contains the raw-string delimiter and cannot be embedded"
            }
        }
    }

    /// Only `"""#####` in a payload would end its literal.
    private static let fence = "#####"

    private static func literal(_ text: String, from path: String) throws -> String {
        guard !text.contains("\"\"\"" + fence) else { throw Trouble.wouldEscape(path) }
        return "\(fence)\"\"\"\n\(text)\n\"\"\"\(fence)"
    }

    /// Written here, so it has no trailing newline.
    private static func inlineLiteral(_ text: String) -> String {
        "\(fence)\"\"\"\n\(text)\n\"\"\"\(fence)"
    }

    static func render(from root: URL) throws -> String {
        func read(_ path: String) throws -> String {
            let url = root.appendingPathComponent(path)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                throw Trouble.missing(url.path)
            }
            // The last newline of the file is part of the literal, so the closing delimiter goes on
            // the next line.
            return text
        }

        // Not formatted: the literals are laid out as their assets.
        var out = """
            // swift-format-ignore-file
            import Foundation

            // Generated by `kmap embed-assets`: do not edit by hand.
            // Edit the files under Assets/ and run `make assets`.

            enum StyleAssets {


            """
        for (at, asset) in assets.enumerated() {
            for line in asset.doc { out += "    \(line)\n" }
            out += "    static let \(asset.property) =\n"
            out += try literal(read(asset.path), from: asset.path)
            out += "\n\n"
            // The style header is between the first 2.
            if at == 0 {
                out += "    static let styleInfo =\n"
                out += inlineLiteral(styleInfo)
                out += "\n\n"
            }
        }
        out += "}\n"
        return out
    }
}
