import Foundation

/// The changes of a section in the TYP file. Each is written at once.
struct TypeSectionChange {
    /// An empty one leaves the size to the device.
    private static let fontStyles = ["", "NoLabel", "SmallFont", "NormalFont", "LargeFont"]

    let url: URL
    let kind: MapElementKind
    let code: Int

    /// The night picture is replaced too, or the old icon would be drawn after dark.
    /// - Parameter old: the pictures on screen.
    /// - Returns: whether there was a night picture.
    func setPicture(_ picture: XpmBlock, over old: TypePictures) throws -> Bool {
        var hasNight = false
        try edit(where: { TypePictures($0) == old }) { source in
            let edited = try TypPictureEdit.setPicture(in: source, kind: kind, code: code, to: picture)
            hasNight = kind == .point && source.section(.point, code)?.nightXpm != nil
            guard hasNight else { return edited }
            return try TypPictureEdit.setPicture(
                in: TypSource.parse(edited),
                kind: kind,
                code: code,
                to: picture,
                tag: "NightXpm"
            )
        }
        return hasNight
    }

    /// Both halves at once. A missing night picture is added.
    /// - Parameter old: the pictures as opened or last saved.
    /// - Returns: the new ones in the file.
    func setHalves(_ day: XpmBlock, night: XpmBlock?, over old: TypePictures) throws -> TypePictures {
        var new = old
        try edit(where: { TypePictures($0) == old }) { source in
            let text = try Self.setting(day, night: night, of: kind, code, in: source)
            new = TypePictures(TypSource.parse(text).section(kind, code))
            return text
        }
        return new
    }

    func addNightColours() throws {
        try TypLibrary.edit(url) { try TypNightEdit.addNightColours(in: $0, kind: kind, code: code) }
    }

    func addNightPicture() throws {
        try TypLibrary.edit(url) { try TypNightEdit.addNightPicture(in: $0, code: code) }
    }

    /// The next of the font sizes that the compiler accepts, in a circle.
    /// - Returns: nil where the size is left to the device.
    func setNextFontStyle(after current: String?) throws -> String? {
        let at = Self.fontStyles.firstIndex(of: current ?? "") ?? 0
        let next = Self.fontStyles[(at + 1) % Self.fontStyles.count]
        let style = next.isEmpty ? nil : next
        try edit(where: { $0.fontStyle == current }) {
            try TypLabelEdit.setFontStyle(in: $0, kind: kind, code: code, to: style)
        }
        return style
    }

    /// - Parameter old: the colour on screen.
    func setLabelColour(_ value: String, night: Bool, over old: String?) throws {
        try edit(where: { (night ? $0.nightLabelColour : $0.dayLabelColour) == old }) {
            try TypLabelEdit.setLabelColour(
                in: $0,
                kind: kind,
                code: code,
                night: night,
                to: ColourWord.isNone(value) ? nil : value
            )
        }
    }

    func setColour(_ value: String, of slot: TypColourSlot) throws {
        // A colour is written by its place in the palette.
        try edit(where: { $0.colourSlots.contains(slot) }) {
            try TypColourEdit.setColour(
                in: $0,
                kind: kind,
                code: code,
                colourIndex: slot.index,
                to: ColourWord.isNone(value) ? nil : value,
                tag: slot.tag
            )
        }
    }

    /// - Parameter old: the label on screen.
    func setLabel(_ value: String, language: Int, over old: String?) throws {
        try edit(where: { $0.label(language: language) == old }) {
            try TypLabelEdit.setLabel(in: $0, kind: kind, code: code, language: language, to: value)
        }
    }

    /// - Throws: `TypLibraryError.changed` where another program has changed the replaced value.
    private func edit(where isAsSeen: (TypSection) -> Bool, _ change: (TypSource) throws -> String) throws {
        try TypLibrary.edit(url) { source in
            guard let section = source.section(kind, code) else { throw TypEditError.noSuchSection(kind, code) }
            guard isAsSeen(section) else { throw TypLibraryError.changed(url.lastPathComponent) }
            return try change(source)
        }
    }

    private static func setting(
        _ day: XpmBlock,
        night: XpmBlock?,
        of kind: MapElementKind,
        _ code: Int,
        in source: TypSource
    ) throws -> String {
        let edited = try TypPictureEdit.setPicture(
            in: source,
            kind: kind,
            code: code,
            to: day,
            // The picture of a point may be a plain `Xpm=`.
            tag: kind == .point && source.section(.point, code)?.dayXpm != nil ? "DayXpm" : nil
        )
        guard let night else { return edited }
        var next = TypSource.parse(edited)
        if next.section(.point, code)?.nightXpm == nil {
            next = TypSource.parse(try TypNightEdit.addNightPicture(in: next, code: code))
        }
        return try TypPictureEdit.setPicture(in: next, kind: kind, code: code, to: night, tag: "NightXpm")
    }
}
