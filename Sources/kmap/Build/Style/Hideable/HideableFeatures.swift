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

    private static let cached = Locked<(all: [HideableFeature], tags: Set<String>)?>(nil)

    static var all: [HideableFeature] { held.all }

    /// What the map draws on its own, as `key=value`.
    static var tags: Set<String> { held.tags }

    private static var held: (all: [HideableFeature], tags: Set<String>) {
        cached.withLock { cached in
            if let cached { return cached }
            let all = curated + HideableCatalogueParser.parse(HideableCatalogue.text())
            let made = (all, Set(all.flatMap(\.tags)))
            cached = made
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
            // A barrier is no point of the custom POI file.
            tags: [],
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
