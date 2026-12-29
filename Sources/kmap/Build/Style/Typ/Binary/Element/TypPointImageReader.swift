/// Reads a picture of a point: a count of solid colours, a mode, the palette and the pixels.
///
/// Mode 0x20 has 28 bits per colour: blue, green, red and 4 of transparency. Mode 0x10 has 1
/// transparent slot after the solid colours. Any other has solid colours only.
struct TypPointImageReader {
    /// 8 bits per pixel.
    private static let mostPaletteColours = 256
    /// The count is a byte, and 0 is for true colour.
    private static let mostSolidColours = 255

    let width: Int
    let height: Int

    static func bitsPerPixel(forColours count: Int) -> Int {
        switch count {
        case 0: return 24
        case 1: return 1
        case ..<4: return 2
        case ..<16: return 4
        default: return 8
        }
    }

    func read(from cursor: inout TypCursor) throws -> TypPointImage {
        let count = cursor.u1()
        let mode = cursor.u1()
        if count == 0 { return try trueColour(from: &cursor, mode: mode) }
        let palette = try palette(from: &cursor, count: count, mode: mode)
        let pixels = try cursor.pixels(
            width: width,
            height: height,
            bitsPerPixel: Self.bitsPerPixel(forColours: palette.count)
        )
        return TypPointImage(width: width, height: height, palette: palette, pixels: pixels)
    }

    private func palette(from cursor: inout TypCursor, count: Int, mode: Int) throws -> [String?] {
        guard mode == 0x20 else {
            return try cursor.colours([Bool](repeating: false, count: count) + (mode == 0x10 ? [true] : []))
        }
        let bytes = try cursor.raw((count * 28 + 7) / 8)
        return (0..<count).map { colour(in: bytes, at: $0 * 28) }
    }

    /// An image without a palette, as `TrueImage` of mkgmap writes it: the colours of the pixels in
    /// 1 run of bits, in mode 0x10 after the clear colour. The palette is made here, empty for too
    /// many colours.
    private func trueColour(from cursor: inout TypCursor, mode: Int) throws -> TypPointImage {
        let clear = mode == 0x10 ? (blue: cursor.u1(), green: cursor.u1(), red: cursor.u1()) : nil
        let bits = mode == 0x20 ? 28 : 24
        let bytes = try cursor.raw((width * height * bits + 7) / 8)
        var palette: [String?] = []
        var slots: [String?: Int] = [:]
        let pixels = (0..<height).map { y in
            (0..<width).map { x -> Int in
                let at = (y * width + x) * bits
                let colour =
                    mode == 0x20 ? colour(in: bytes, at: at) : solid(in: bytes, at: at, clear: clear)
                if let slot = slots[colour] { return slot }
                slots[colour] = palette.count
                palette.append(colour)
                return palette.count - 1
            }
        }
        let fits =
            palette.count <= Self.mostPaletteColours
            && palette.filter { $0 != nil }.count <= Self.mostSolidColours
        return TypPointImage(width: width, height: height, palette: fits ? palette : [], pixels: pixels)
    }

    /// Nil from half transparent on. 0 is opaque and 15 clear.
    private func colour(in bytes: [UInt8], at start: Int) -> String? {
        Self.bits(bytes, start + 24, 4) >= 8 ? nil : solid(in: bytes, at: start, clear: nil)
    }

    private func solid(in bytes: [UInt8], at start: Int, clear: (blue: Int, green: Int, red: Int)?) -> String? {
        let blue = Self.bits(bytes, start, 8)
        let green = Self.bits(bytes, start + 8, 8)
        let red = Self.bits(bytes, start + 16, 8)
        if let clear, clear == (blue, green, red) { return nil }
        return RGB(red: UInt8(red), green: UInt8(green), blue: UInt8(blue)).hex
    }

    /// The low bit first.
    private static func bits(_ bytes: [UInt8], _ start: Int, _ count: Int) -> Int {
        var value = 0
        for bit in 0..<count {
            let at = start + bit
            value |= ((Int(bytes[at / 8]) >> (at % 8)) & 1) << bit
        }
        return value
    }
}
