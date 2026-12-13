enum ProfileData {
    static func of(_ profile: BuildProfile, store: SettingsStore) -> JSONValue {
        [
            "id": .string(profile.id),
            "name": .string(profile.name),
            "current": .bool(profile.id == store.currentProfile.id),
            "summary": .string(ProfileText.line(profile.choices)),
            "choices": of(profile.choices, store: store)
        ]
    }

    static func of(_ choices: BuildChoices, store: SettingsStore) -> JSONValue {
        [
            "mapName": .string(choices.productName.isEmpty ? BuildRecipe.defaultProductName : choices.productName),
            "style": .string(choices.styleID),
            "contours": .bool(choices.contours),
            "interval": .int(choices.contourInterval),
            "dem": .bool(choices.demLayer),
            "summits": .bool(choices.fixSummits),
            "sources": .string(choices.demSources),
            "levels": .string(choices.levelsID),
            "labels": .string(choices.labelLanguageID),
            "codePage": .int(choices.codePage),
            "split": .string(choices.splitMode),
            "parts": .int(choices.parts),
            "format": .string(choices.format),
            "hide": .array(choices.hiddenFeatures.map(JSONValue.string)),
            "zoomPlan": .string(ProfileText.zoomPlanName(choices, store: store)),
            "route": .bool(choices.routable),
            "repairEnds": .bool(choices.healRoadEnds),
            "index": .bool(choices.searchIndex),
            "wordIndex": .bool(choices.splitNameIndex),
            "houseNumbers": .bool(choices.houseNumbers),
            "sea": .bool(choices.generateSea),
            "descriptions": .string(choices.descriptions),
            "customPOIs": .bool(choices.customPOIs),
            "theme": .string(choices.theme),
            "overlap": .int(choices.shapeOverlap),
            "landOverlap": .int(choices.landOverlap)
        ]
    }
}
