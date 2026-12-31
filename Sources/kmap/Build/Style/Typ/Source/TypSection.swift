import Foundation

/// 1 `[_point]`, `[_line]` or `[_polygon]` block of a TYP source.
struct TypSection {
    let kind: MapElementKind
    let code: Int

    /// The block in `TypSource.lines`, from its header through `[end]`. An edit replaces lines
    /// inside it and leaves the comments around.
    let lines: Range<Int>

    /// Right above the header, and inside the block.
    let comments: [String]

    /// The `String=` entries, in file order.
    let labels: [(language: Int, text: String)]

    let fontStyle: String?
    let dayLabelColour: String?
    let nightLabelColour: String?
    let lineWidth: Int?
    let borderWidth: Int?
    let usesOrientation: Bool

    /// The `Xpm=` of a line or polygon.
    let xpm: XpmBlock?
    /// The `DayXpm=` of a point.
    let dayXpm: XpmBlock?
    /// The `NightXpm=` of a point.
    let nightXpm: XpmBlock?

    var hex: String { TypeMeaning.hex(code) }

    /// Under whichever tag it is.
    var picture: XpmBlock? {
        if let dayXpm, !dayXpm.isSolid { return dayXpm }
        if let xpm, !xpm.isSolid { return xpm }
        return nil
    }

    /// Nil without anything for the night. A point has a 2nd picture. A pattern has 1 set of pixels
    /// and 2 pairs of colours, the 2nd for the night.
    var nightPicture: XpmBlock? { nightPicture(of: picture) }

    /// Whether every pixel is clear, as in third-party styles that name 1 colour.
    var patternIsBlank: Bool {
        guard let picture, let grid = picture.pixels() else { return false }
        return !grid.contains { $0.contains { $0 != nil } }
    }

    /// In declaration order.
    var colours: [String?] { (dayXpm ?? xpm)?.colours ?? [] }

    var colourSlots: TypColourSlots { TypColourSlots(of: self) }

    /// 1 colour by day and 1 by night, for a row of a list.
    var representativeColours: (day: String?, night: String?) {
        let night = kind == .point && picture != nil ? nightXpm?.dominantColour : colourSlots.night.first?.colour
        if let picture { return (picture.dominantColour, night) }
        return (colourSlots.day.first?.colour, night)
    }

    /// The code of the English label to edit. Other programs give it one of its own.
    var englishLanguage: Int {
        label(language: TypLanguage.english) == nil ? TypLanguage.common : TypLanguage.english
    }
    /// An empty label counts only without the common one.
    var englishLabel: String? {
        let labels = [TypLanguage.english, TypLanguage.common].compactMap { label(language: $0) }
        return labels.first { !$0.isEmpty } ?? labels.first
    }
    var russianLabel: String? { label(language: TypLanguage.russian) }

    /// - Parameter picture: the one of the section, or the same with other colours.
    func nightPicture(of picture: XpmBlock?) -> XpmBlock? {
        if kind == .point { return nightXpm }
        guard let picture, picture.palette.count >= 4 else { return nil }
        let night = picture.colours
        return picture.replacingColour(at: 0, with: night[2])
            .replacingColour(at: 1, with: night[3])
    }

    /// Nil without a label that is not empty.
    func name(preferringRussian russian: Bool) -> String? {
        [russian ? russianLabel : nil, englishLabel].compactMap(\.self).first { !$0.isEmpty }
    }

    func label(language: Int) -> String? {
        labels.first { $0.language == language }?.text
    }
}
