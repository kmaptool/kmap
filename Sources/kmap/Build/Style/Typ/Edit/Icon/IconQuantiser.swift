/// Turns pixels into a palette and rows of keys. The most used colours are kept, the others go to
/// the nearest of those.
struct IconQuantiser {
    /// The count is a byte, and 0 is for true colour. The transparent colour is 1 more.
    private static let mostSolidColours = 255
    /// A TYP has no alpha: a pixel is solid from here on, else clear.
    private static let alphaThreshold: UInt8 = 128

    private let size: Int
    /// Nil for clear.
    private let pixels: [RGB?]
    private let softPixels: Int

    /// - Parameter grid: of `size` x `size`.
    init(_ grid: Bitmap, size: Int) {
        self.size = size
        let rgba = grid.rgba
        let starts = stride(from: 0, to: rgba.count, by: 4)
        pixels = starts.map { at in
            rgba[at + 3] >= Self.alphaThreshold ? RGB(red: rgba[at], green: rgba[at + 1], blue: rgba[at + 2]) : nil
        }
        softPixels = starts.filter { rgba[$0 + 3] > 0 && rgba[$0 + 3] < 255 }.count
    }

    func icon(ofFile nominal: (width: Int, height: Int)) -> ImportedIcon {
        let tally = pixels.reduce(into: [RGB: Int]()) { tally, pixel in
            if let pixel { tally[pixel, default: 0] += 1 }
        }
        // Ties by colour, for the same result every time.
        let ordered = tally.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
        let kept = Array(ordered.prefix(Self.mostSolidColours))
        var slots = Dictionary(uniqueKeysWithValues: kept.enumerated().map { ($1, $0) })
        for colour in ordered.dropFirst(kept.count) { slots[colour] = Self.nearest(to: colour, among: kept) }

        let colours: [RGB?] = kept + (pixels.contains(nil) ? [nil] : [])
        let keyWidth = XpmKey.width(forColours: colours.count)
        let keys = colours.indices.map { XpmKey.key($0, width: keyWidth) }
        let rows = (0..<size).map { y in
            pixels[y * size..<(y + 1) * size].map { pixel in keys[pixel.flatMap { slots[$0] } ?? kept.count] }.joined()
        }
        let block = XpmBlock(
            width: size,
            height: size,
            declaredColours: colours.count,
            charsPerPixel: keyWidth,
            palette: zip(keys, colours).map { (key: $0, colour: $1?.hex) },
            rows: rows
        )
        return ImportedIcon(
            block: block,
            sourceWidth: nominal.width,
            sourceHeight: nominal.height,
            sourceColours: tally.count,
            paletteSize: colours.count,
            softEdgePixels: softPixels
        )
    }

    private static func nearest(to colour: RGB, among kept: [RGB]) -> Int {
        kept.indices.min { kept[$0].distance(to: colour) < kept[$1].distance(to: colour) } ?? 0
    }
}
