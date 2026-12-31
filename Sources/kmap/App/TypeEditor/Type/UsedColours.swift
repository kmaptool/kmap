import Foundation

/// The colours of a TYP, for the colour picker.
enum UsedColours {
    /// Most-used first.
    static func of(_ source: TypSource, limit: Int) -> [String] {
        var uses: [String: Int] = [:]
        for section in source.sections {
            let palettes = [section.xpm, section.dayXpm, section.nightXpm].flatMap { $0?.palette ?? [] }
            for colour in palettes.map(\.colour) + [section.dayLabelColour, section.nightLabelColour] {
                guard let colour else { continue }
                uses[colour.uppercased(), default: 0] += 1
            }
        }
        // Ties by colour, so that the order does not change between frames.
        return uses.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(limit).map(\.key)
    }
}
