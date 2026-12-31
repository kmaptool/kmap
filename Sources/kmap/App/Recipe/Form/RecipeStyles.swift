import Foundation

/// The styles of the form, and the requested one.
struct RecipeStyles {
    private(set) var all: [MapStyle] = []
    /// Kept even where no style has it.
    var wantedID: String?

    /// The requested id, if no style has it.
    var missingID: String? {
        guard !all.isEmpty, let wantedID, StyleCatalog.find(wantedID, in: all) == nil else { return nil }
        return wantedID
    }

    /// - Parameter style: becomes the requested one, or stays if the catalog has it.
    @MainActor
    mutating func loadIfNeeded(_ ctx: AppContext, choosing style: inout MapStyle) {
        guard all.isEmpty else { return }
        if wantedID == nil { wantedID = ctx.settings.settings.defaultStyleID }
        all = ctx.styles.availableStyles()
        if let wantedID, let wanted = StyleCatalog.find(wantedID, in: all) {
            style = wanted
        } else if !all.contains(where: { $0.id == style.id }), let first = all.first {
            style = first
        }
    }

    /// Wraps round at the ends.
    func next(to style: MapStyle, by delta: Int) -> MapStyle? {
        guard !all.isEmpty else { return nil }
        let at = all.firstIndex { $0.id == style.id } ?? 0
        return all[((at + delta) % all.count + all.count) % all.count]
    }
}
