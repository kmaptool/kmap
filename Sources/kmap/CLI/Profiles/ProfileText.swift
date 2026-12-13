enum ProfileText {
    static func line(_ choices: BuildChoices) -> String {
        var parts = ["style \(choices.styleID)"]
        if !choices.productName.isEmpty { parts.append("map name \(choices.productName)") }
        parts.append(choices.contours ? "contours \(choices.contourInterval) m" : "no contours")
        parts.append(choices.demLayer ? "DEM" : "no DEM")
        if choices.contours || choices.demLayer { parts.append(choices.demSources) }
        parts.append("levels \(choices.levelsID)")
        parts.append("labels \(choices.labelLanguageID)")
        parts.append(choices.codePage == 0 ? "code page by region" : "code page \(choices.codePage)")
        parts.append("split \(choices.splitMode)" + (choices.splitMode == "custom" ? " \(choices.parts)" : ""))
        if choices.format != OutputFormat.img.rawValue { parts.append("format \(choices.format)") }
        if !choices.hiddenFeatures.isEmpty {
            parts.append("hides \(choices.hiddenFeatures.joined(separator: ","))")
        }
        return parts.joined(separator: " · ")
    }

    static func rows(_ profile: BuildProfile, store: SettingsStore) -> [(String, String)] {
        let c = profile.choices
        let current = profile.id == store.currentProfile.id
        func onOff(_ value: Bool) -> String { value ? "on" : "off" }
        var rows: [(String, String)] = [
            ("name", profile.name + (current ? "  (open in the interface)" : "")),
            ("map-name", c.productName.isEmpty ? BuildRecipe.defaultProductName : c.productName),
            ("style", c.styleID),
            ("contours", c.contours ? "on · every \(c.contourInterval) m" : "off"),
            ("dem", onOff(c.demLayer)),
            ("summits", onOff(c.fixSummits)),
            ("sources", c.demSources),
            ("levels", c.levelsID),
            ("zoom-plan", zoomPlanName(c, store: store)),
            ("labels", c.labelLanguageID),
            ("code-page", c.codePage == 0 ? "auto — the region's own" : "\(c.codePage)"),
            ("route", onOff(c.routable)),
            ("repair-ends", onOff(c.healRoadEnds)),
            ("index", onOff(c.searchIndex)),
            ("word-index", onOff(c.splitNameIndex)),
            ("house-numbers", onOff(c.houseNumbers)),
            ("sea", onOff(c.generateSea)),
            ("descriptions", c.descriptions),
            ("custom-pois", onOff(c.customPOIs)),
            ("theme", c.theme),
            ("split", c.splitMode + (c.splitMode == "custom" ? " · \(c.parts) file(s)" : "")),
            ("format", c.format),
            ("overlap", "\(c.shapeOverlap) · land \(c.landOverlap)")
        ]
        if !c.hiddenFeatures.isEmpty {
            rows.append(("hide", c.hiddenFeatures.joined(separator: ",")))
        }
        return rows
    }

    static func zoomPlanName(_ choices: BuildChoices, store: SettingsStore) -> String {
        choices.zoomPlan(among: store.settings.zoomPlans).name
    }
}
