import Foundation

/// The language of the interface and its texts. A key is the English text, shown where there is no
/// translation. The translations are in `Strings`.
enum L10n {
    private static let chosen = Locked(Lang.en)

    static var current: Lang { chosen.withLock { $0 } }

    /// - Returns: the language, and whether it has to be stored. Without a stored one, or with an
    ///   unknown one, it is that of the system.
    static func resolve(
        stored: String,
        system: [String] = Locale.preferredLanguages
    ) -> (language: Lang, store: Bool) {
        if let known = Lang(rawValue: stored) { return (known, false) }
        return (Lang.fromSystem(system), true)
    }

    @discardableResult
    static func bootstrap(_ store: SettingsStore) -> Lang {
        let decision = resolve(stored: store.settings.uiLanguage)
        use(decision.language, in: decision.store ? store : nil)
        return decision.language
    }

    /// Stored where there is a store. The language is in use even if that fails.
    @discardableResult
    static func use(_ language: Lang, in store: SettingsStore? = nil) -> Result<Void, Error> {
        chosen.withLock { $0 = language }
        return store?.update { $0.uiLanguage = language.rawValue } ?? .success(())
    }

    static func text(_ key: String) -> String { KeyNames.shown(in: Strings.text(key, in: current) ?? key) }

    /// The form for `count`, or the "other" one, or the text without forms.
    static func text(_ key: String, count: Int) -> String {
        let forms = Strings.plural(key, in: current)
        guard let form = forms?[PluralForm.name(for: count, in: current)] ?? forms?["other"] else { return text(key) }
        return KeyNames.shown(in: form)
    }
}
