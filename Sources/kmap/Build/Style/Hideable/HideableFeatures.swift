import Foundation

enum HideableFeatures {
    /// Several lines each, or actions that must stay: the generator cannot express them.
    private static let curated: [HideableFeature] = [
        contextual(
            id: "barriers-fence",
            name: "Gates in fences and walls around plots",
            note: "somebody's front gate — the bulk of village clutter",
            context: "fence"
        ),

        contextual(
            id: "barriers-minor",
            name: "Gates on drives and service roads",
            note: "the drive itself is mapped as a road",
            context: "minor"
        ),

        contextual(
            id: "barriers-path",
            name: "Barriers on paths and tracks",
            note: "a gate here may be locked — usually worth keeping",
            context: "path"
        ),

        contextual(
            id: "barriers-other",
            name: "Barriers elsewhere",
            note: "on major roads, or standing on no way at all",
            context: nil
        )
    ]

    private static let cached = Locked<[HideableFeature]?>(nil)

    static var all: [HideableFeature] {
        cached.withLock { held in
            if let held { return held }
            let made = curated + HideableCatalogueParser.parse(HideableCatalogue.text())
            held = made
            return made
        }
    }

    static var categories: [String] {
        var seen: [String] = []
        for feature in all where !seen.contains(feature.category) {
            seen.append(feature.category)
        }
        return seen
    }

    static func feature(id: String) -> HideableFeature? {
        all.first { $0.id == id }
    }

    static func forget() {
        cached.withLock { $0 = nil }
    }

    private static func contextual(
        id: String,
        name: String,
        note: String,
        context: String?
    ) -> HideableFeature {
        let hiddenAction =
            "    {add name='${barrier|subst:\"_=> \"}'}"
            + "  # kmap: hidden — actions kept, type dropped"
        return HideableFeature(
            id: id,
            name: name,
            category: "Barriers and gates",
            note: note,
            // The .gpi does not know the way a barrier stands on, so any choice drops them all.
            tag: "barrier=*",
            substitutions: BarrierRules.groups.map { group in
                (
                    file: "points",
                    old: BarrierRules.rule(for: group, context: context),
                    new: BarrierRules.condition(group, context: context) + "\n" + hiddenAction
                )
            }
        )
    }
}
