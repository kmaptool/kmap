import Foundation

enum RecipeLabel {
    static func plan(_ plan: ZoomPlan) -> String {
        guard let ladder = LevelsProfile.with(id: plan.levelsID) else { return plan.shownName }
        return plan.shownName + "  ·  " + ladder.name
    }

    static func codePage(_ page: Int) -> String {
        let alphabet: String
        switch page {
        case 0: return t("by region") + "  ·  " + t("1251 for Cyrillic names, 1252 for the rest")
        case CodePage.westernEuropean: alphabet = t("western Europe")
        case CodePage.cyrillic: alphabet = t("Cyrillic")
        case CodePage.centralEuropean: alphabet = t("central Europe")
        case CodePage.utf8: alphabet = t("Unicode")
        default: return "\(page)"
        }
        return "\(page)  ·  " + alphabet
    }

    static func theme(_ theme: TypTheme) -> String {
        switch theme {
        case .all: t("Day and night")
        case .day: t("Day only")
        case .night: t("Night only")
        }
    }

    /// In map units and in metres.
    static func overlap(_ units: Int) -> String {
        guard units > 0 else { return t("off") + "  ·  " + t("a tile stops on its frame") }
        let metres = Int((Double(units) / GarminGrid.unitsPerDegree * GroundMetres.perDegree).rounded())
        let size =
            metres >= 1000
            ? t("about %@ km", String(format: "%.1f", Double(metres) / 1000.0)) : t("about %d m", metres)
        return "\(units)  ·  " + size
    }
}
