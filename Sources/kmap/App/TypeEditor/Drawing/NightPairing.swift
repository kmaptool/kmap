import Foundation

/// The night picture of a point as the day drawing in other colours.
enum NightPairing {
    /// `night` with the palette keys of the day. Nil for different drawings: of another size, or
    /// with 2 night colours for 1 of the day. A true-colour picture has no palette to pair.
    static func aligned(_ night: XpmBlock, to day: XpmBlock) -> XpmBlock? {
        guard night.width == day.width, night.height == day.height, !day.isTrueColour, !night.isTrueColour
        else { return nil }
        var nightOf: [Int: Int] = [:]
        for (dayRow, nightRow) in zip(PixelGrid(day).rows, PixelGrid(night).rows) {
            for (d, n) in zip(dayRow, nightRow) {
                guard night.palette.indices.contains(n) else { return nil }
                guard let seen = nightOf[d] else {
                    nightOf[d] = n
                    continue
                }
                guard night.palette[seen].colour == night.palette[n].colour else { return nil }
            }
        }
        // A day colour without pixels takes the night colour at its place.
        let colours = day.palette.enumerated().map { at, entry in
            (nightOf[at] ?? (at < night.palette.count ? at : nil)).map { night.palette[$0].colour } ?? entry.colour
        }
        return repainted(day, with: colours)
    }

    /// The drawing of `day` in the colours of `night`. A colour missing at night is that of the
    /// day.
    static func night(_ night: XpmBlock, onTheDrawingOf day: XpmBlock) -> XpmBlock {
        let colours = day.palette.enumerated().map { at, entry in
            at < night.palette.count ? night.palette[at].colour : entry.colour
        }
        return repainted(day, with: colours)
    }

    private static func repainted(_ day: XpmBlock, with colours: [String?]) -> XpmBlock {
        XpmBlock(
            width: day.width,
            height: day.height,
            declaredColours: day.palette.count,
            charsPerPixel: day.charsPerPixel,
            palette: zip(day.palette, colours).map { (key: $0.key, colour: $1) },
            rows: day.rows
        )
    }
}
