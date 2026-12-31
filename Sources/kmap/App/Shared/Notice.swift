import Foundation

/// The last row of a screen: a message in green, or a refusal in red. Drawn over other text.
struct Notice {
    private(set) var text: String?
    private(set) var isError = false

    mutating func say(_ text: String, error: Bool = false) {
        // An error may have several lines.
        self.text = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        isError = error
    }

    /// - Returns: whether the last change could not be saved.
    @discardableResult
    mutating func sayUnsaved(_ settings: SettingsStore) -> Bool { sayUnsaved(settings.saveFailure) }

    @discardableResult
    mutating func sayUnsaved(_ failure: Error?) -> Bool {
        guard let failure else { return false }
        say(Self.unsaved(failure), error: true)
        return true
    }

    /// - Returns: whether the file is missing, so that the command is refused.
    mutating func sayMissing(_ file: URL?) -> Bool {
        guard let file else { return false }
        say(TypLibraryError.notFound(PathText.display(file)).localizedDescription, error: true)
        return true
    }

    mutating func clear() { text = nil }

    func draw(into s: Surface, rect: Rect, theme: Theme) {
        guard let text else { return }
        let style = Style(fg: isError ? theme.danger : theme.ok, bg: theme.appBg)
        Self.draw(text, style, into: s, rect: rect)
    }

    static func unsaved(_ failure: Error) -> String {
        t("could not save the settings: %@", failure.localizedDescription)
    }

    /// Also for a question in the same row. A long text is cut in the middle, as it may begin with
    /// a path and end with the reason or the keys.
    static func draw(_ text: String, _ style: Style, into s: Surface, rect: Rect) {
        s.fill(Rect(x: rect.x, y: rect.maxY - 1, w: rect.w, h: 1), style)
        s.text(rect.x, rect.maxY - 1, truncateMiddle(text, to: rect.w), style)
    }
}
