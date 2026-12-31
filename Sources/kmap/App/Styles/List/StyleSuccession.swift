import Foundation

/// The replacement of a deleted style, as the default and in the profiles.
@MainActor
struct StyleSuccession {
    let style: MapStyle
    let use: StyleUse
    /// Nil where no style is left.
    let next: MapStyle?

    /// Nil where the deleted style was not in use.
    /// - Parameter left: a library style is preferred to a built-in one.
    init?(of style: MapStyle, among left: [MapStyle], in settings: Settings) {
        use = StyleUse(of: style, in: settings)
        guard !use.isEmpty else { return nil }
        self.style = style
        next =
            left.first { $0.libraryFile != nil } ?? left.first { $0.id == MapStyle.placeholder.id } ?? left.first
    }

    var message: String {
        guard let next else { return t("deleted %@ — nothing is left to be the default", style.name) }
        return use.isDefault
            ? t("deleted %@ — it was the default, which is now %@", style.name, next.name)
            : tn("deleted %2$@ — %1$d profile(s) now build with %3$@", use.profiles, style.name, next.name)
    }
}
