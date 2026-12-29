/// 1 drawing of a compiled TYP.
struct TypElement {
    let kind: MapElementKind
    /// Several codes may share a drawing.
    var type: Int
    var subtype: Int

    /// Day ink, day background, night ink, night background, as many as there are. Nil is
    /// transparent.
    let colours: [String?]

    /// Palette indices per pixel, for a pattern.
    let bitmap: [[Int]]?
    /// For a line, its thickness.
    let bitmapHeight: Int

    /// Of a point, each with its own palette.
    let dayImage: TypPointImage?
    let nightImage: TypPointImage?

    let labels: [(language: Int, text: String)]
    let fontStyle: String?
    let dayLabelColour: String?
    let nightLabelColour: String?

    let lineWidth: Int?
    let borderWidth: Int?
    let usesOrientation: Bool

    /// False where the element does not end at the start of the next one. Its colours and labels
    /// may still be right.
    var exact: Bool

    /// The code as in the rules and the source. A point always includes the subtype: 0x2a00 is type
    /// 0x2a, subtype 0. A line or polygon only for an extended type: 0x10208 is type 0x102, subtype
    /// 0x08.
    var code: Int {
        kind == .point || type > 0xFF ? (type << 8) | subtype : type
    }
}
