import Foundation

/// The last line of a screen: news, or a refusal in red.
struct Notice {
    private(set) var text: String?
    private(set) var isError = false

    mutating func say(_ text: String, error: Bool = false) {
        self.text = text
        isError = error
    }

    /// In red, where the settings file refused the last change.
    /// - Returns: whether it did.
    @discardableResult
    mutating func sayUnsaved(_ settings: SettingsStore) -> Bool { sayUnsaved(settings.saveFailure) }

    @discardableResult
    mutating func sayUnsaved(_ failure: Error?) -> Bool {
        guard let failure else { return false }
        say(t("could not save the settings: %@", failure.localizedDescription), error: true)
        return true
    }

    mutating func clear() { text = nil }

    func draw(into s: Surface, rect: Rect, theme: Theme) {
        s.statusLine(text, isError: isError, rect: rect, theme: theme)
    }
}
