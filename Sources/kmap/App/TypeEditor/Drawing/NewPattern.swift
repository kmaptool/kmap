import Foundation

/// A pattern for a line or a polygon without one, in its own colours. Saved unchanged, it looks the
/// same, except for a line wider than 7 pixels and a half without a colour, which the format cannot
/// have in a pattern.
enum NewPattern {
    private static let width = 32
    private static let polygonHeight = 32
    /// 3 bits in the format.
    private static let mostLineHeight = 7

    static func picture(for section: TypSection) -> XpmBlock? {
        let slots = section.colourSlots
        let border = section.kind == .line && slots.day.count == 2 ? max(0, section.borderWidth ?? 0) : 0
        let halves = [slots.day, slots.night].map { pair($0, isCased: border > 0) }
        guard let day = halves[0] ?? halves[1], let night = halves[1] ?? halves[0] else { return nil }

        let ink = String(repeating: "!", count: width), background = String(repeating: ".", count: width)
        let rows: [String]
        switch section.kind {
        case .polygon: rows = Array(repeating: ink, count: polygonHeight)
        case .line:
            // The casing is the background on both sides of the fill.
            let casing = min(border, (mostLineHeight - 1) / 2)
            let fill = min(mostLineHeight - 2 * casing, max(1, section.lineWidth ?? 1))
            let side = Array(repeating: background, count: casing)
            rows = side + Array(repeating: ink, count: fill) + side
        case .point: return nil
        }

        // Ink and background by day, then by night, as in the format.
        let palette: [(key: String, colour: String?)] = [
            (key: "!", colour: day.ink), (key: ".", colour: day.background),
            (key: "3", colour: night.ink), (key: "4", colour: night.background)
        ]
        return XpmBlock(
            width: width,
            height: rows.count,
            declaredColours: palette.count,
            charsPerPixel: 1,
            palette: palette,
            rows: rows
        )
    }

    /// Nil without a colour. The background is clear without a casing.
    private static func pair(_ slots: [TypColourSlot], isCased: Bool) -> (ink: String?, background: String?)? {
        let colours = slots.map(\.colour)
        if isCased, colours.count == 2 { return colours.contains { $0 != nil } ? (colours[0], colours[1]) : nil }
        return colours.compactMap { $0 }.first.map { ($0, nil) }
    }
}
