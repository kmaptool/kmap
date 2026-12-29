/// The palette of a line or polygon in its day half and its night half.
///
/// mkgmap draws a pattern by bits, the ink first, and moves a clear ink behind the other colour,
/// separately for day and night. So the keys of the halves are paired by bit.
struct PaletteHalves {
    private typealias Entry = (key: String, colour: String?)

    private let block: XpmBlock
    private let day: [Entry]
    private let night: [Entry]
    /// The entries of each half in the order of the bits.
    private let dayBits: [Int]
    private let nightBits: [Int]

    /// Nil without night colours.
    init?(of section: TypSection) {
        let slots = section.colourSlots
        guard !slots.night.isEmpty, let block = section.xpm else { return nil }
        let day = Array(block.palette.prefix(slots.day.count))
        let night = Array(block.palette.dropFirst(slots.day.count))
        let pattern = !block.isSolid && day.count == 2 && night.count == 2
        func bits(_ half: [Entry]) -> [Int] {
            pattern && half[0].colour == nil ? [1, 0] : Array(half.indices)
        }
        self.block = block
        self.day = day
        self.night = night
        dayBits = bits(day)
        nightBits = bits(night)
    }

    /// The block with 1 half: the day keys with the day colours, or by night with the night ones.
    func keeping(_ theme: TypTheme) -> XpmBlock {
        let palette = opaque(theme == .night ? nightUnderDayKeys() : day)
        return XpmBlock(
            width: block.width,
            height: block.height,
            declaredColours: palette.count,
            charsPerPixel: block.charsPerPixel,
            palette: palette,
            rows: rows()
        )
    }

    private func nightUnderDayKeys() -> [Entry] {
        var palette = day
        for (day, night) in zip(dayBits, nightBits) { palette[day].colour = self.night[night].colour }
        return palette
    }

    /// mkgmap refuses a solid that is all clear: it gets the colour of the other half.
    private func opaque(_ palette: [Entry]) -> [Entry] {
        guard block.isSolid, palette.allSatisfy({ $0.colour == nil }),
            let shown = block.palette.first(where: { $0.colour != nil })?.colour
        else { return palette }
        return [(palette[0].key, shown)] + palette.dropFirst()
    }

    /// With the night keys replaced by the day keys of the same bits, the only ones in the cut
    /// palette.
    private func rows() -> [String] {
        // Of entries with 1 key the later wins, as in mkgmap.
        let dayKey = Dictionary(
            zip(dayBits, nightBits).map { (night[$1].key, day[$0].key) },
            uniquingKeysWith: { _, later in later }
        )
        let width = max(1, block.charsPerPixel)
        return block.rows.map { row in
            var out = ""
            var rest = Substring(row)
            while !rest.isEmpty {
                let pixel = String(rest.prefix(width))
                out += dayKey[pixel] ?? pixel
                rest = rest.dropFirst(width)
            }
            return out
        }
    }
}
