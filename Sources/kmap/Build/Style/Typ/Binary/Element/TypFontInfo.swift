/// How the label of an element is set.
struct TypFontInfo {
    private static let styles = [
        0: "Default", 1: "NoLabel", 2: "SmallFont", 3: "NormalFont", 4: "LargeFont"
    ]

    var style: String?
    var day: String?
    var night: String?

    init() {}

    init(from cursor: inout TypCursor) throws {
        let flags = cursor.u1()
        style = Self.styles[flags & 7]
        if flags & 8 != 0 { day = try cursor.rgb() }
        if flags & 0x10 != 0 { night = try cursor.rgb() }
        // 0x60 is a byte and 2 colours. No known file has another mix.
        if flags & 0x60 == 0x60 {
            _ = try cursor.raw(7)
        } else if flags & 0x60 != 0 {
            throw TypReadError.truncated
        }
        if flags & 0x80 != 0 { throw TypReadError.truncated }
    }
}
