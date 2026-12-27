import Foundation

/// A rule for what the stock style does not draw. It shows only where a palette paints it.
struct AddedLayer {
    private static let groundLayer = "# --- kmap: ground a borrowed style may draw"
    private static let wallLayer = "# --- kmap: city wall"
    private static let outlineLayer = "# --- kmap: building outlines"

    static let all: [AddedLayer] = [
        AddedLayer(
            name: "plateau, salt pond, greenhouses",
            file: "polygons",
            marker: groundLayer,
            text: """
                \(groundLayer) ------------------------------------
                # Drawn only by a style with a picture for the number.

                natural=fell [0x1f resolution 19]
                landuse=salt_pond [0x28 resolution 20]
                landuse=greenhouse_horticulture | landuse=greenhouse [0x29 resolution 21]
                """
        ),
        AddedLayer(
            name: "city wall",
            file: "lines",
            marker: wallLayer,
            text: """
                \(wallLayer) ---------------------------------------------------

                # `continue`, so what is inside is still drawn.
                barrier=city_wall [0x32 resolution 22 continue]
                """
        ),
        AddedLayer(
            name: "building outlines",
            file: "lines",
            marker: outlineLayer,
            text: """
                \(outlineLayer) --------------------------------------------
                # `continue`, so the fill is still drawn.

                building=* & building!=no [0x2f resolution 24 continue]
                """
        )
    ]

    let name: String
    let file: String
    let marker: String
    let text: String
}
