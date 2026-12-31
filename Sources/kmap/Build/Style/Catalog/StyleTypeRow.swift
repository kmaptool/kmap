import Foundation

/// 1 type code: what the rules mean by it, and how the TYP draws it. Either can be missing.
struct StyleTypeRow {
    let kind: MapElementKind
    let code: Int

    let meaning: TypeMeaning?
    /// By the default rules, where this style's are silent.
    let reference: TypeMeaning?
    let section: TypSection?

    var hex: String { TypeMeaning.hex(code) }
    var isEmitted: Bool { meaning != nil }
    var isStyled: Bool { section != nil }

    /// Of this style, or of the default rules where it is silent.
    var tags: [String] { meaning?.tags ?? reference?.tags ?? [] }

    /// 1 drawing serves them all.
    var meaningCount: Int { tags.count }

    /// As the device prints it: `String=`, then what Garmin means by the exact code, the OSM tag,
    /// what Garmin means by the type, the number.
    func name(preferringRussian russian: Bool) -> String {
        if let name = section?.name(preferringRussian: russian) { return name }
        // The same words in every style, so the 8 rows of place=city read apart.
        if let universal = GarminStandard.exactMeaning(kind, code, russian: russian) {
            return universal
        }
        if let first = tags.first { return first }
        if let standard = GarminStandard.meaning(kind, code, russian: russian) {
            return standard
        }
        return hex
    }

    func tagColumn(preferringRussian russian: Bool) -> String {
        let shown = name(preferringRussian: russian)
        if !tags.isEmpty {
            let rest = tags.first == shown ? Array(tags.dropFirst()) : tags
            return rest.joined(separator: ", ")
        }
        guard section?.name(preferringRussian: true) != nil else { return "" }
        let meaning = GarminStandard.meaning(kind, code, russian: russian) ?? ""
        return meaning == shown ? "" : meaning
    }
}
