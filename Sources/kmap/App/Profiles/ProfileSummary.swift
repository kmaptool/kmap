import Foundation

enum ProfileSummary {
    /// - Parameter styles: for the name of the style.
    static func lines(of choices: BuildChoices, styles: [MapStyle] = []) -> [String] {
        let labels = LabelLanguage.all.first { $0.id == choices.labelLanguageID } ?? .local
        let map = [
            choices.contours ? t("contours every %d m", choices.contourInterval) : t("no contours"),
            choices.demLayer ? t("with the DEM layer") : t("no DEM"),
            LevelsProfile.with(id: choices.levelsID)?.name,
            t("labels: %@", labels.name),
            choices.codePage == 0 ? t("code page by region") : t("code page %d", choices.codePage)
        ]
        var lines = [
            map.compactMap(\.self).joined(separator: "  ·  "),
            t("style: %@", StyleCatalog.find(choices.styleID, in: styles)?.name ?? choices.styleID)
        ]
        let format = OutputFormat(rawValue: choices.format) ?? .img
        if format.writesCardFiles {
            lines.append(SplitMode(settingsID: choices.splitMode, count: choices.parts).label)
        }
        if format != .img { lines.append(format.label) }
        let hidden = choices.hiddenFeatures.count
        if hidden > 0 { lines.append(tn("%d feature(s) left off the map", hidden)) }
        return lines
    }
}
