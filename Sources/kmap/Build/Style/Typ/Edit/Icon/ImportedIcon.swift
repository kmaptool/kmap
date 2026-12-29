/// A drawing made of a picture file, and what was changed for it.
struct ImportedIcon {
    let block: XpmBlock

    let sourceWidth: Int
    let sourceHeight: Int

    /// Distinct opaque colours of the resampled picture, before the palette was capped.
    let sourceColours: Int
    /// With the transparent one.
    let paletteSize: Int

    /// Pixels neither solid nor clear before the import. A picture drawn on the pixel grid has
    /// none.
    let softEdgePixels: Int

    var wasExactSize: Bool { sourceWidth == block.width && sourceHeight == block.height }

    /// The most important first.
    var warnings: [String] {
        var out: [String] = []
        if !wasExactSize {
            out.append(
                "scaled from \(sourceWidth)×\(sourceHeight) — a drawing made for one size rarely survives another"
            )
        }
        if softEdgePixels > 0 {
            out.append(
                "\(softEdgePixels) pixel(s) were part-transparent and had to be made solid or clear; a TYP has no alpha"
            )
        }
        if sourceColours > paletteSize {
            out.append("\(sourceColours) colours reduced to \(paletteSize)")
        }
        return out
    }
}
