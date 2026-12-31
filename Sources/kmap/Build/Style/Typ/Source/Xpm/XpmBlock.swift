/// An `Xpm=` block: a list of solid colours, or a bitmap.
///
/// The header is 4 numbers: width, height, count of colours, characters per pixel. A width of 0
/// means colours only.
struct XpmBlock: Equatable {
    /// 8 bits per pixel.
    static let mostColours = 256
    /// Garmin icons are 255 x 255 at most, patterns 32 wide.
    static let mostPixels = 1 << 20

    let width: Int
    let height: Int
    let declaredColours: Int
    let charsPerPixel: Int

    /// In declaration order. A nil colour is `none`, transparent.
    let palette: [(key: String, colour: String?)]

    /// Verbatim, `charsPerPixel` characters per pixel.
    let rows: [String]

    var isSolid: Bool { width == 0 || height == 0 }

    /// The pixels are colours, not keys of a palette.
    var isTrueColour: Bool { palette.isEmpty && !isSolid }

    /// False for a damaged header, which may have any numbers.
    var hasValidSize: Bool {
        (0...Self.mostPixels).contains(width) && (0...Self.mostPixels).contains(height)
            && width * height <= Self.mostPixels
    }

    var isBlank: Bool {
        guard let grid = pixels() else { return true }
        return !grid.contains { $0.contains { $0 != nil } }
    }

    /// In declaration order, nil for transparent.
    var colours: [String?] { palette.map(\.colour) }

    /// Of most opaque pixels. Without pixels, the first opaque entry of the palette.
    var dominantColour: String? {
        guard let grid = pixels() else { return colours.compactMap { $0 }.first }
        var tally: [String: Int] = [:]
        for row in grid {
            for case let pixel? in row { tally[pixel, default: 0] += 1 }
        }
        // Ties by colour, for the same result every time.
        return tally.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key
    }

    static func == (a: XpmBlock, b: XpmBlock) -> Bool {
        a.width == b.width && a.height == b.height
            && a.declaredColours == b.declaredColours && a.charsPerPixel == b.charsPerPixel
            && a.rows == b.rows
            && a.palette.map(\.key) == b.palette.map(\.key)
            && a.palette.map(\.colour) == b.palette.map(\.colour)
    }

    /// Every pixel with the key of this entry takes the colour. `self` for an index out of range.
    func replacingColour(at index: Int, with colour: String?) -> XpmBlock {
        guard palette.indices.contains(index) else { return self }
        var updated = palette
        updated[index] = (key: palette[index].key, colour: colour)
        return XpmBlock(
            width: width,
            height: height,
            declaredColours: declaredColours,
            charsPerPixel: charsPerPixel,
            palette: updated,
            rows: rows
        )
    }

    /// With another palette entry, not used by any pixel.
    func adding(_ entry: (key: String, colour: String?)) -> XpmBlock {
        XpmBlock(
            width: width,
            height: height,
            declaredColours: palette.count + 1,
            charsPerPixel: charsPerPixel,
            palette: palette + [entry],
            rows: rows
        )
    }

    /// Cropped or padded with transparent pixels, from the top left corner. Unchanged where the
    /// palette has no room for a transparent entry.
    /// - Parameter clearAt: the transparent entry to pad with, as one also clear by night.
    func resized(width: Int, height: Int, clearAt: Int? = nil) -> XpmBlock {
        XpmResizer(block: self, width: width, height: height).resized(clearAt: clearAt)
    }

    /// Nil where transparent. Nil as a whole for a solid block.
    func pixels() -> [[String?]]? {
        guard !isSolid, charsPerPixel > 0, hasValidSize else { return nil }
        var lookup: [String: String?] = [:]
        for entry in palette { lookup[entry.key] = entry.colour }

        var grid: [[String?]] = []
        for row in rows.prefix(height) {
            var out: [String?] = []
            var index = row.startIndex
            while index < row.endIndex, out.count < width {
                let next = row.index(index, offsetBy: charsPerPixel, limitedBy: row.endIndex) ?? row.endIndex
                out.append(lookup[String(row[index..<next])] ?? nil)
                index = next
            }
            // Short rows of a damaged file.
            while out.count < width { out.append(nil) }
            grid.append(out)
        }
        while grid.count < height { grid.append(Array(repeating: nil, count: width)) }
        return grid
    }
}
