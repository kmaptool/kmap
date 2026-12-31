/// The colours of a section by day and by night, paired by role.
///
/// 2 solid colours are day and night. 4 are fill and casing on a cased line, or ink and background
/// in a pattern, by day and then by night. A point has 2 blocks.
struct TypColourSlots {
    let day: [TypColourSlot]
    /// Empty where the section has day colours only.
    let night: [TypColourSlot]

    init(of section: TypSection) {
        if section.kind == .point {
            // A plain `Xpm=` is the day picture, as in mkgmap.
            day = Self.numbered(section.dayXpm ?? section.xpm, tag: section.dayXpm != nil ? "DayXpm" : "Xpm")
            night = Self.numbered(section.nightXpm, tag: "NightXpm")
            return
        }
        let colours = section.xpm?.colours ?? []
        let patterned = section.xpm.map { !$0.isSolid } ?? false
        let cased = (section.borderWidth ?? 0) > 0
        func slot(_ role: String, _ index: Int) -> TypColourSlot {
            TypColourSlot(role: role, tag: "Xpm", index: index, colour: colours[index])
        }
        // As in the documentation of the TYP compiler.
        let names =
            patterned ? (t("Ink"), t("Background")) : cased ? (t("Fill"), t("Casing")) : (t("Colour"), t("Colour 2"))
        switch colours.count {
        case 4:
            day = [slot(names.0, 0), slot(names.1, 1)]
            night = [slot(names.0, 2), slot(names.1, 3)]
        case 2 where patterned || cased:
            // Both are of the day: the device makes the night pair itself.
            day = [slot(names.0, 0), slot(names.1, 1)]
            night = []
        case 2:
            day = [slot(t("Colour"), 0)]
            night = [slot(t("Colour"), 1)]
        default:
            day = colours.indices.map { slot(colours.count > 1 ? t("Colour %d", $0 + 1) : t("Colour"), $0) }
            night = []
        }
    }

    func contains(_ slot: TypColourSlot) -> Bool { day.contains(slot) || night.contains(slot) }

    private static func numbered(_ block: XpmBlock?, tag: String) -> [TypColourSlot] {
        (block?.colours ?? []).enumerated().map {
            TypColourSlot(role: t("Colour %d", $0.offset + 1), tag: tag, index: $0.offset, colour: $0.element)
        }
    }
}
